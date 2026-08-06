const { S3Client, GetObjectCommand, PutObjectCommand } = require("@aws-sdk/client-s3");
const { DynamoDBClient } = require("@aws-sdk/client-dynamodb");
const { DynamoDBDocumentClient, UpdateCommand } = require("@aws-sdk/lib-dynamodb");
const { SQSClient, SendMessageCommand } = require("@aws-sdk/client-sqs");
const { TextractClient, GetDocumentAnalysisCommand } = require("@aws-sdk/client-textract");

const s3 = new S3Client({ region: process.env.AWS_REGION });
const ddbDoc = DynamoDBDocumentClient.from(new DynamoDBClient({ region: process.env.AWS_REGION }));
const sqs = new SQSClient({ region: process.env.AWS_REGION });
const textract = new TextractClient({ region: process.env.AWS_REGION });

const BUCKET = process.env.LANDING_BUCKET;
const ENRICHED_PREFIX = process.env.ENRICHED_PREFIX || "enriched/";
const STATE_TABLE = process.env.STATE_TABLE_NAME;
const QUEUE_URL = process.env.ENRICHMENT_QUEUE_URL;
const CONFIDENCE_THRESHOLDS = {
  critical: parseFloat(process.env.CONFIDENCE_THRESHOLD_CRITICAL || "0.95"),
  secondary: parseFloat(process.env.CONFIDENCE_THRESHOLD_SECONDARY || "0.85"),
  low: parseFloat(process.env.CONFIDENCE_THRESHOLD_LOW || "0.70"),
};

exports.handler = async (event) => {
  const records = extractSNSEvents(event);

  const results = [];
  for (const record of records) {
    try {
      const result = await processRecord(record);
      results.push(result);
    } catch (err) {
      console.error("Error processing enrichment record", err);
      results.push({ status: "error", error: err.message, record });
    }
  }

  return {
    statusCode: 200,
    body: JSON.stringify({ processed: results.length, results }),
  };
};

function extractSNSEvents(event) {
  if (event.Records) {
    return event.Records.map((r) => {
      if (r.EventSource === "aws:sns") {
        return JSON.parse(r.Sns.Message);
      }
      return null;
    }).filter(Boolean);
  }
  if (event.source === "aws.textract") {
    return [event];
  }
  return [];
}

async function processRecord(record) {
  const { JobId, Status, DocumentLocation, ClientRequestToken: correlationId } = record;
  const correlationId2 = correlationId || record.correlationId;

  if (Status === "FAILED") {
    await updateStateStatus(correlationId2, "ENRICHMENT_FAILED");
    return { status: "failed", correlationId: correlationId2 };
  }

  let textractBlocks = [];
  if (JobId) {
    textractBlocks = await fetchTextractResults(JobId);
    await writeRawEvidence(correlationId2, "textract", textractBlocks);
  }

  const syncResults = await fetchSyncResults(correlationId2);

  const normalizedEvent = buildNormalizedEvent({
    correlationId: correlationId2,
    textractBlocks,
    syncResults,
    record,
  });

  const autoAccept = evaluateConfidence(normalizedEvent);

  normalizedEvent.autoAccept = autoAccept;
  normalizedEvent.state = autoAccept ? "VALIDATED" : "PENDING_REVIEW";

  await updateStateStatus(correlationId2, normalizedEvent.state, normalizedEvent);

  await publishToQueue(normalizedEvent);

  return {
    status: "enriched",
    correlationId: correlationId2,
    state: normalizedEvent.state,
    autoAccept,
  };
}

async function fetchTextractResults(jobId) {
  let blocks = [];
  let nextToken;

  do {
    const response = await textract.send(new GetDocumentAnalysisCommand({
      JobId: jobId,
      NextToken: nextToken,
      MaxResults: 100,
    }));
    blocks = blocks.concat(response.Blocks || []);
    nextToken = response.NextToken;
  } while (nextToken);

  return blocks;
}

async function writeRawEvidence(correlationId, source, data) {
  const key = `${ENRICHED_PREFIX}${correlationId}/${source}.json`;
  await s3.send(new PutObjectCommand({
    Bucket: BUCKET,
    Key: key,
    Body: JSON.stringify(data),
    ContentType: "application/json",
    ServerSideEncryption: "aws:kms",
    SSEKMSKeyId: process.env.KMS_KEY_ID,
    Metadata: {
      "correlation-id": correlationId,
      "source": source,
    },
  }));
  return key;
}

async function fetchSyncResults(correlationId) {
  const results = {};
  const prefixes = ["comprehend_pii", "comprehend_phi", "textract"];

  for (const prefix of prefixes) {
    const key = `${ENRICHED_PREFIX}${correlationId}/${prefix}.json`;
    try {
      const response = await s3.send(new GetObjectCommand({
        Bucket: BUCKET,
        Key: key,
      }));
      const body = await response.Body.transformToString();
      results[prefix] = JSON.parse(body);
    } catch {
      // Not all sources may exist
    }
  }

  return results;
}

function buildNormalizedEvent(context) {
  const { correlationId, textractBlocks, syncResults, record } = context;

  const extractedFields = extractFields(textractBlocks);
  const piiEntities = syncResults.comprehend_pii?.Entities || [];
  const phiEntities = syncResults.comprehend_phi?.Entities || [];
  const tableData = extractTables(textractBlocks);
  const formData = extractForms(textractBlocks);
  const overallConfidence = computeOverallConfidence(extractedFields, piiEntities, tableData);

  return {
    version: "1.0.0",
    eventType: "enrichment.completed",
    correlationId,
    timestamp: new Date().toISOString(),
    provenance: record.DocumentLocation?.S3ObjectName
      ? { bucket: record.DocumentLocation.S3Bucket, key: record.DocumentLocation.S3ObjectName }
      : {},
    extractedFields,
    piiEntities,
    phiEntities,
    tables: tableData,
    forms: formData,
    confidence: overallConfidence,
    metadata: {
      aiServices: determineAIServices(textractBlocks, syncResults),
      pageCount: textractBlocks.length > 0
        ? new Set(textractBlocks.filter((b) => b.BlockType === "PAGE").map((b) => b.Page)).size
        : 0,
      totalBlocks: textractBlocks.length,
    },
  };
}

function extractFields(blocks) {
  if (!blocks || blocks.length === 0) return {};

  const fields = {};

  const keyValueSets = blocks.filter((b) => b.BlockType === "KEY_VALUE_SET");
  for (const kv of keyValueSets) {
    if (kv.EntityTypes?.includes("KEY")) {
      const key = getTextFromRelationships(blocks, kv, "VALUE");
      const value = getTextFromRelationships(blocks, kv, "CHILD");
      if (key && value) {
        fields[key] = {
          value,
          confidence: kv.Confidence || 0,
        };
      }
    }
  }

  return fields;
}

function getTextFromRelationships(blocks, block, relationshipType) {
  const rel = block.Relationships?.find((r) => r.Type === relationshipType);
  if (!rel) return null;

  return rel.Ids.map((id) => {
    const target = blocks.find((b) => b.Id === id);
    return target?.Text || "";
  }).filter(Boolean).join(" ");
}

function extractTables(blocks) {
  if (!blocks || blocks.length === 0) return [];

  const tables = [];
  const tableBlocks = blocks.filter((b) => b.BlockType === "TABLE");

  for (const table of tableBlocks) {
    const cellRelationships = table.Relationships?.find((r) => r.Type === "CHILD");
    if (!cellRelationships) continue;

    const cells = cellRelationships.Ids.map((id) => blocks.find((b) => b.Id === id)).filter(Boolean);

    const rows = {};
    for (const cell of cells) {
      const row = cell.RowIndex || 1;
      const col = cell.ColumnIndex || 1;
      if (!rows[row]) rows[row] = {};
      rows[row][col] = {
        text: cell.Text || "",
        confidence: cell.Confidence || 0,
      };
    }

    tables.push({
      rowCount: Object.keys(rows).length,
      colCount: Math.max(...Object.values(rows).map((r) => Math.max(...Object.keys(r).map(Number)))),
      confidence: table.Confidence || 0,
      cells: rows,
    });
  }

  return tables;
}

function extractForms(blocks) {
  if (!blocks || blocks.length > 0 === false) return [];

  const formEntries = [];
  const keyValues = blocks.filter((b) => b.BlockType === "KEY_VALUE_SET");
  for (const kv of keyValues) {
    if (kv.EntityTypes?.includes("KEY")) {
      const keyText = kv.Relationships?.find((r) => r.Type === "CHILD")
        ?.Ids.map((id) => blocks.find((b) => b.Id === id)?.Text).filter(Boolean).join(" ") || "";

      const valueRel = kv.Relationships?.find((r) => r.Type === "VALUE");
      const valueText = valueRel
        ?.Ids.map((id) => {
          const vb = blocks.find((b) => b.Id === id);
          return vb?.Relationships?.find((r) => r.Type === "CHILD")
            ?.Ids.map((cid) => blocks.find((b) => b.Id === cid)?.Text).filter(Boolean).join(" ") || vb?.Text || "";
        }).filter(Boolean).join(" ") || "";

      formEntries.push({
        key: keyText,
        value: valueText,
        confidence: kv.Confidence || 0,
      });
    }
  }

  return formEntries;
}

function computeOverallConfidence(fields, piiEntities, tables) {
  const allConfidences = [];
  let byCategory = {};

  const fieldValues = Object.values(fields);
  if (fieldValues.length > 0) {
    const criticalConfidences = [];
    const secondaryConfidences = [];
    const lowConfidences = [];

    fieldValues.forEach((fv, i) => {
      const cat = i < Math.ceil(fieldValues.length * 0.2)
        ? "critical"
        : i < Math.ceil(fieldValues.length * 0.6)
          ? "secondary"
          : "low";
      allConfidences.push(fv.confidence);
      if (cat === "critical") criticalConfidences.push(fv.confidence);
      else if (cat === "secondary") secondaryConfidences.push(fv.confidence);
      else lowConfidences.push(fv.confidence);
    });

    byCategory = {
      critical: criticalConfidences.length > 0
        ? criticalConfidences.reduce((a, b) => a + b, 0) / criticalConfidences.length
        : 0,
      secondary: secondaryConfidences.length > 0
        ? secondaryConfidences.reduce((a, b) => a + b, 0) / secondaryConfidences.length
        : 0,
      low: lowConfidences.length > 0
        ? lowConfidences.reduce((a, b) => a + b, 0) / lowConfidences.length
        : 0,
    };
  }

  const piiConfidence = piiEntities.length > 0
    ? piiEntities.reduce((sum, e) => sum + (e.Score || 0), 0) / piiEntities.length
    : 1;

  const tableConfidence = tables.length > 0
    ? tables.reduce((sum, t) => sum + (t.confidence || 0), 0) / tables.length
    : 1;

  return {
    overall: fieldValues.length > 0
      ? fieldValues.reduce((sum, fv) => sum + fv.confidence, 0) / fieldValues.length
      : 0,
    byCategory,
    piiDetection: piiConfidence,
    tableExtraction: tableConfidence,
    minConfidence: fieldValues.length > 0
      ? Math.min(...fieldValues.map((fv) => fv.confidence))
      : 0,
  };
}

function evaluateConfidence(event) {
  const { confidence } = event;
  if (!confidence || !confidence.byCategory) return false;

  const { critical, secondary, low } = confidence.byCategory;

  if (critical < CONFIDENCE_THRESHOLDS.critical) return false;
  if (secondary < CONFIDENCE_THRESHOLDS.secondary) return false;
  if (low < CONFIDENCE_THRESHOLDS.low) return false;

  return true;
}

async function updateStateStatus(correlationId, status, enrichedData) {
  const updateExpr = "SET #status = :status, updatedAt = :updatedAt";
  const exprAttrNames = { "#status": "status" };
  const exprAttrValues = {
    ":status": status,
    ":updatedAt": new Date().toISOString(),
  };

  if (enrichedData) {
    updateExpr.concat(", confidence = :confidence, autoAccept = :autoAccept");
    exprAttrValues[":confidence"] = enrichedData.confidence;
    exprAttrValues[":autoAccept"] = enrichedData.autoAccept;
  }

  await ddbDoc.send(new UpdateCommand({
    TableName: STATE_TABLE,
    Key: {
      pk: `DOC#${correlationId}`,
      sk: "META",
    },
    UpdateExpression: updateExpr,
    ExpressionAttributeNames: exprAttrNames,
    ExpressionAttributeValues: exprAttrValues,
  }));
}

async function publishToQueue(normalizedEvent) {
  const eventPayload = {
    correlationId: normalizedEvent.correlationId,
    eventType: normalizedEvent.eventType,
    version: normalizedEvent.version,
    state: normalizedEvent.state,
    timestamp: normalizedEvent.timestamp,
    autoAccept: normalizedEvent.autoAccept,
    confidence: normalizedEvent.confidence,
    metadata: normalizedEvent.metadata,
    provenance: normalizedEvent.provenance,
    _s3Pointer: true,
    _s3Key: `${ENRICHED_PREFIX}${normalizedEvent.correlationId}/normalized.json`,
  };

  await sqs.send(new SendMessageCommand({
    QueueUrl: QUEUE_URL,
    MessageBody: JSON.stringify(eventPayload),
    MessageDeduplicationId: normalizedEvent.correlationId,
    MessageAttributes: {
      correlationId: {
        DataType: "String",
        StringValue: normalizedEvent.correlationId,
      },
      eventType: {
        DataType: "String",
        StringValue: normalizedEvent.eventType,
      },
      state: {
        DataType: "String",
        StringValue: normalizedEvent.state,
      },
    },
  }));

  const normalizedKey = `${ENRICHED_PREFIX}${normalizedEvent.correlationId}/normalized.json`;
  await s3.send(new PutObjectCommand({
    Bucket: BUCKET,
    Key: normalizedKey,
    Body: JSON.stringify(normalizedEvent),
    ContentType: "application/json",
    ServerSideEncryption: "aws:kms",
    SSEKMSKeyId: process.env.KMS_KEY_ID,
    Metadata: {
      "correlation-id": normalizedEvent.correlationId,
      "event-type": normalizedEvent.eventType,
      "state": normalizedEvent.state,
    },
  }));
}

function determineAIServices(textractBlocks, syncResults) {
  const services = [];
  if (textractBlocks && textractBlocks.length > 0) services.push("textract");
  if (syncResults.comprehend_pii) services.push("comprehend_pii");
  if (syncResults.comprehend_phi) services.push("comprehend_phi");
  return services;
}