const { S3Client, GetObjectCommand, CopyObjectCommand, HeadObjectCommand } = require("@aws-sdk/client-s3");
const { DynamoDBClient } = require("@aws-sdk/client-dynamodb");
const { DynamoDBDocumentClient, PutCommand } = require("@aws-sdk/lib-dynamodb");
const { TextractClient, AnalyzeDocumentCommand, StartDocumentAnalysisCommand } = require("@aws-sdk/client-textract");
const { ComprehendClient, DetectPIIEntitiesCommand } = require("@aws-sdk/client-comprehend");
const { ComprehendMedicalClient, DetectPHICommand } = require("@aws-sdk/client-comprehendmedical");
const crypto = require("crypto");

const s3 = new S3Client({ region: process.env.AWS_REGION });
const ddbDoc = DynamoDBDocumentClient.from(new DynamoDBClient({ region: process.env.AWS_REGION }));
const textract = new TextractClient({ region: process.env.AWS_REGION });
const comprehend = new ComprehendClient({ region: process.env.AWS_REGION });
const comprehendMedical = new ComprehendMedicalClient({ region: process.env.AWS_REGION });

const BUCKET = process.env.LANDING_BUCKET;
const STATE_TABLE = process.env.STATE_TABLE_NAME;
const ENRICHMENT_QUEUE_URL = process.env.ENRICHMENT_QUEUE_URL;
const KMS_KEY_ID = process.env.KMS_KEY_ID;

const MAX_OBJECT_SIZE = 104857600;
const ASYNC_PAGE_THRESHOLD = 5;

const MAGIC_BYTES = {
  "application/pdf": [0x25, 0x50, 0x44, 0x46],
  "image/tiff": [0x49, 0x49, 0x2a, 0x00],
  "image/tiff": [0x4d, 0x4d, 0x00, 0x2a],
  "image/jpeg": [0xff, 0xd8, 0xff],
  "image/png": [0x89, 0x50, 0x4e, 0x47],
};

const MIME_MAP = {
  pdf: "application/pdf",
  tif: "image/tiff",
  tiff: "image/tiff",
  jpg: "image/jpeg",
  jpeg: "image/jpeg",
  png: "image/png",
};

exports.handler = async (event) => {
  if (event.quarantine) {
    return handleQuarantine(event);
  }

  const detail = extractS3Detail(event);
  if (!detail) {
    return { statusCode: 400, body: JSON.stringify({ error: "Unrecognized event format" }) };
  }

  const { bucket, key, size } = detail;

  if (size > MAX_OBJECT_SIZE) {
    return quarantine(bucket, key, "Object exceeds maximum allowed size");
  }

  const extension = key.split(".").pop().toLowerCase();
  const expectedMime = MIME_MAP[extension];
  if (!expectedMime) {
    return quarantine(bucket, key, `Unsupported file extension: .${extension}`);
  }

  const magicValid = await verifyMagicBytes(bucket, key, expectedMime);
  if (!magicValid) {
    return quarantine(bucket, key, "Magic byte MIME mismatch");
  }

  const contentHash = await computeContentHash(bucket, key);
  const duplicate = await checkDuplicate(contentHash);
  if (duplicate) {
    return quarantine(bucket, key, "Duplicate content by hash");
  }

  const correlationId = crypto.randomUUID();
  const tenant = extractTenant(key);

  await writeStateRecord(correlationId, tenant, key, contentHash, size, "RECEIVED");

  const pageCount = estimatePageCount(key, size);
  const dispatchType = pageCount > ASYNC_PAGE_THRESHOLD ? "async" : "sync";

  if (dispatchType === "async") {
    await dispatchAsync(bucket, key, correlationId, extension);
  } else {
    await dispatchSync(bucket, key, correlationId, extension);
  }

  return {
    statusCode: 200,
    body: JSON.stringify({
      correlationId,
      key,
      bucket,
      contentType: expectedMime,
      pageCount,
      dispatchType,
      status: "enrichment_dispatched",
    }),
  };
};

function extractS3Detail(event) {
  if (event.Records?.[0]?.s3) {
    const r = event.Records[0].s3;
    return {
      bucket: r.bucket.name,
      key: decodeURIComponent(r.object.key.replace(/\+/g, " ")),
      size: r.object.size,
    };
  }
  if (event.source === "aws.s3" && event["detail-type"] === "Object Created") {
    return {
      bucket: event.detail.bucket.name,
      key: event.detail.object.key,
      size: event.detail.object.size,
    };
  }
  return null;
}

async function verifyMagicBytes(bucket, key, expectedMime) {
  const command = new GetObjectCommand({
    Bucket: bucket,
    Key: key,
    Range: "bytes=0-7",
  });
  const response = await s3.send(command);
  const chunk = await response.Body.transformToByteArray();

  const expectedBytes = MAGIC_BYTES[expectedMime];
  if (!expectedBytes) {
    return true;
  }

  for (let i = 0; i < expectedBytes.length; i++) {
    if (chunk[i] !== expectedBytes[i]) {
      return false;
    }
  }
  return true;
}

async function computeContentHash(bucket, key) {
  const command = new GetObjectCommand({ Bucket: bucket, Key: key });
  const response = await s3.send(command);
  const body = await response.Body.transformToByteArray();
  return crypto.createHash("sha256").update(Buffer.from(body)).digest("hex");
}

async function checkDuplicate(contentHash) {
  const head = new HeadObjectCommand({
    Bucket: BUCKET,
    Key: `quarantine/duplicates/${contentHash}.marker`,
  });
  try {
    await s3.send(head);
    return true;
  } catch {
    return false;
  }
}

function extractTenant(key) {
  const parts = key.split("/");
  return parts.length > 1 ? parts[1] : "default";
}

async function writeStateRecord(correlationId, tenant, key, contentHash, size, status) {
  const ttl = Math.floor(Date.now() / 1000) + 7776000;
  await ddbDoc.send(new PutCommand({
    TableName: STATE_TABLE,
    Item: {
      pk: `DOC#${correlationId}`,
      sk: "META",
      correlationId,
      tenant,
      key,
      contentHash,
      size,
      status,
      ttl,
      createdAt: new Date().toISOString(),
    },
  }));
}

async function dispatchSync(bucket, key, correlationId, extension) {
  const mime = MIME_MAP[extension] || "application/octet-stream";
  const documentBytes = await readDocumentBytes(bucket, key);

  if (mime === "application/pdf" || mime.startsWith("image/")) {
    const textractResult = await textract.send(new AnalyzeDocumentCommand({
      Document: { Bytes: documentBytes },
      FeatureTypes: ["FORMS", "TABLES"],
    }));
    await writeEnrichedEvent(bucket, key, correlationId, "textract", textractResult);
  }

  const textContent = await extractTextContent(documentBytes, mime);
  if (textContent && textContent.length > 0) {
    const piiResult = await comprehend.send(new DetectPIIEntitiesCommand({
      Text: textContent,
      LanguageCode: "en",
    }));
    await writeEnrichedEvent(bucket, key, correlationId, "comprehend_pii", piiResult);

    const phiResult = await comprehendMedical.send(new DetectPHICommand({
      Text: textContent,
    }));
    await writeEnrichedEvent(bucket, key, correlationId, "comprehend_phi", phiResult);
  }
}

async function dispatchAsync(bucket, key, correlationId, extension) {
  await textract.send(new StartDocumentAnalysisCommand({
    DocumentLocation: {
      S3Object: {
        Bucket: bucket,
        Name: key,
      },
    },
    FeatureTypes: ["FORMS", "TABLES"],
    NotificationChannel: {
      SNSTopicArn: process.env.TEXTRACT_SNS_TOPIC_ARN,
      RoleArn: process.env.TEXTRACT_ROLE_ARN || "",
    },
    ClientRequestToken: correlationId,
  }));
}

async function readDocumentBytes(bucket, key) {
  const command = new GetObjectCommand({ Bucket: bucket, Key: key });
  const response = await s3.send(command);
  const body = await response.Body.transformToByteArray();
  return Buffer.from(body);
}

async function extractTextContent(documentBytes, mime) {
  if (mime === "application/pdf") {
    const result = await textract.send(new DetectDocumentTextCommand({
      Document: { Bytes: documentBytes },
    }));
    return result.Blocks?.filter((b) => b.BlockType === "LINE").map((b) => b.Text).join("\n") || "";
  }
  return "";
}

async function writeEnrichedEvent(bucket, key, correlationId, source, payload) {
  const enrichedKey = `enriched/${correlationId}/${source}.json`;
  await s3.send(new PutObjectCommand({
    Bucket: bucket,
    Key: enrichedKey,
    Body: JSON.stringify(payload),
    ContentType: "application/json",
    ServerSideEncryption: "aws:kms",
    SSEKMSKeyId: KMS_KEY_ID,
    Metadata: {
      "correlation-id": correlationId,
      "source": source,
    },
  }));
}

async function handleQuarantine(event) {
  return quarantine(event.bucket, event.key, event.reason || "Quarantined by rule");
}

async function quarantine(bucket, key, reason) {
  const newKey = key.replace("landing/", "quarantine/");
  await s3.send(new CopyObjectCommand({
    Bucket: bucket,
    CopySource: `/${bucket}/${key}`,
    Key: newKey,
    ServerSideEncryption: "aws:kms",
    SSEKMSKeyId: KMS_KEY_ID,
    Metadata: {
      "quarantine-reason": reason,
      "quarantined-at": new Date().toISOString(),
    },
    MetadataDirective: "REPLACE",
  }));
  return {
    statusCode: 202,
    body: JSON.stringify({ status: "quarantined", key: newKey, reason }),
  };
}

function estimatePageCount(key, size) {
  const ext = key.split(".").pop().toLowerCase();
  if (ext === "pdf") {
    return Math.max(1, Math.floor(size / 50000));
  }
  return 1;
}