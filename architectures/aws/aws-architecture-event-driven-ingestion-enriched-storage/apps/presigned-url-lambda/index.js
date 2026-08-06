const { S3Client, PutObjectCommand } = require("@aws-sdk/client-s3");
const { getSignedUrl } = require("@aws-sdk/s3-request-presigner");
const { KMSClient, GenerateDataKeyCommand } = require("@aws-sdk/client-kms");
const crypto = require("crypto");

const s3 = new S3Client({ region: process.env.AWS_REGION });
const kms = new KMSClient({ region: process.env.AWS_REGION });

const BUCKET_NAME = process.env.BUCKET_NAME;
const KMS_KEY_ID = process.env.KMS_KEY_ID;

exports.handler = async (event) => {
  const { tenant, filename, contentType, fileSize } = parseRequest(event);

  if (fileSize > 104857600) {
    return respond(400, { error: "File size exceeds maximum allowed (100 MB)" });
  }

  const correlationId = crypto.randomUUID();
  const date = new Date();
  const key = `landing/${tenant}/${date.getUTCFullYear()}/${String(date.getUTCMonth() + 1).padStart(2, "0")}/${String(date.getUTCDate()).padStart(2, "0")}/${correlationId}-${filename}`;

  const command = new PutObjectCommand({
    Bucket: BUCKET_NAME,
    Key: key,
    ContentType: contentType,
    ServerSideEncryption: "aws:kms",
    SSEKMSKeyId: KMS_KEY_ID,
    Metadata: {
      "correlation-id": correlationId,
      "original-filename": filename,
      "tenant": tenant,
    },
  });

  const presignedUrl = await getSignedUrl(s3, command, { expiresIn: 900 });

  return respond(200, {
    url: presignedUrl,
    key,
    bucket: BUCKET_NAME,
    correlationId,
    expiresIn: 900,
  });
};

function parseRequest(event) {
  if (event.httpMethod === "POST" && event.body) {
    const body = typeof event.body === "string" ? JSON.parse(event.body) : event.body;
    return {
      tenant: body.tenant || "default",
      filename: body.filename,
      contentType: body.contentType || "application/octet-stream",
      fileSize: body.fileSize || 0,
    };
  }
  return {
    tenant: event.queryStringParameters?.tenant || "default",
    filename: event.queryStringParameters?.filename,
    contentType: event.queryStringParameters?.contentType || "application/octet-stream",
    fileSize: parseInt(event.queryStringParameters?.fileSize || "0", 10),
  };
}

function respond(statusCode, body) {
  return {
    statusCode,
    headers: {
      "Content-Type": "application/json",
      "Access-Control-Allow-Origin": "*",
    },
    body: JSON.stringify(body),
  };
}