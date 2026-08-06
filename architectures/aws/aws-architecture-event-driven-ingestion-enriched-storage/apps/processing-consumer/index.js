const { S3Client, GetObjectCommand } = require("@aws-sdk/client-s3");
const { DynamoDBClient } = require("@aws-sdk/client-dynamodb");
const { DynamoDBDocumentClient, GetCommand, UpdateCommand, PutCommand } = require("@aws-sdk/lib-dynamodb");
const { SQSClient, ReceiveMessageCommand, DeleteMessageCommand, DeleteMessageBatchCommand } = require("@aws-sdk/client-sqs");
const { EventBridgeClient, PutEventsCommand } = require("@aws-sdk/client-eventbridge");
const { AugmentedAIRuntimeClient, CreateHumanLoopCommand } = require("@aws-sdk/client-augmented-ai-runtime");

const s3 = new S3Client({ region: process.env.AWS_REGION });
const ddbDoc = DynamoDBDocumentClient.from(new DynamoDBClient({ region: process.env.AWS_REGION }));
const sqs = new SQSClient({ region: process.env.AWS_REGION });
const events = new EventBridgeClient({ region: process.env.AWS_REGION });
const a2i = new AugmentedAIRuntimeClient({ region: process.env.AWS_REGION });

const QUEUE_URL = process.env.ENRICHMENT_QUEUE_URL;
const BUCKET = process.env.LANDING_BUCKET;
const ENRICHED_PREFIX = process.env.ENRICHED_PREFIX || "enriched/";
const STATE_TABLE = process.env.STATE_TABLE_NAME;
const EVENT_BUS = process.env.EVENT_BUS_NAME;
const CORRELATION_NS = process.env.CORRELATION_NS || "edies";

const CONFIDENCE_THRESHOLDS = {
  critical: parseFloat(process.env.CONFIDENCE_THRESHOLD_CRITICAL || "0.95"),
  secondary: parseFloat(process.env.CONFIDENCE_THRESHOLD_SECONDARY || "0.85"),
  low: parseFloat(process.env.CONFIDENCE_THRESHOLD_LOW || "0.70"),
};

const POLL_INTERVAL_MS = parseInt(process.env.POLL_INTERVAL_MS || "20000", 10);
const BATCH_SIZE = parseInt(process.env.SQS_BATCH_SIZE || "10", 10);
const VISIBILITY_TIMEOUT = parseInt(process.env.VISIBILITY_TIMEOUT || "360", 10);

let running = true;
let messagesInFlight = 0;

process.on("SIGTERM", async () => {
  console.log(JSON.stringify({ level: "info", message: "Received SIGTERM, draining in-flight messages", messagesInFlight }));
  running = false;
  const maxWait = 120000;
  const start = Date.now();
  while (messagesInFlight > 0 && (Date.now() - start) < maxWait) {
    await new Promise((resolve) => setTimeout(resolve, 1000));
  }
  console.log(JSON.stringify({ level: "info", message: "Shutdown complete" }));
  process.exit(0);
});

async function poll() {
  while (running) {
    try {
      const response = await sqs.send(new ReceiveMessageCommand({
        QueueUrl: QUEUE_URL,
        MaxNumberOfMessages: BATCH_SIZE,
        WaitTimeSeconds: 20,
        VisibilityTimeout: VISIBILITY_TIMEOUT,
        MessageAttributeNames: ["correlationId", "eventType", "state"],
      }));

      const messages = response.Messages || [];
      if (messages.length > 0) {
        messagesInFlight += messages.length;
        const results = await Promise.allSettled(messages.map((msg) => processMessage(msg)));
        messagesInFlight -= messages.length;

        const failedReceipts = [];
        for (let i = 0; i < results.length; i++) {
          const result = results[i];
          const msg = messages[i];
          if (result.status === "fulfilled" && result.value === true) {
            await deleteMessage(msg.ReceiptHandle);
          } else if (result.status === "rejected") {
            console.error(JSON.stringify({
              level: "error",
              message: "Message processing permanently failed",
              correlationId: msg.MessageAttributes?.correlationId?.StringValue || "unknown",
              error: result.reason?.message || String(result.reason),
            }));
          }
        }
      }
    } catch (err) {
      if (err.name === "RequestAbortedError" || err.name === "AbortError") {
        continue;
      }
      console.error(JSON.stringify({ level: "error", message: "Poll loop error", error: err.message }));
      if (running) {
        await new Promise((resolve) => setTimeout(resolve, 5000));
      }
    }
  }
}

async function processMessage(msg) {
  const body = JSON.parse(msg.Body || "{}");
  const correlationId = msg.MessageAttributes?.correlationId?.StringValue || body.correlationId;

  if (!correlationId) {
    console.warn(JSON.stringify({ level: "warn", message: "Message missing correlationId, deleting" }));
    return true;
  }

  const stateFromQueue = msg.MessageAttributes?.state?.StringValue || body.state;
  if (stateFromQueue === "VALIDATED") {
    return true;
  }

  if (await isAlreadyProcessed(correlationId)) {
    return true;
  }

  let normalizedEvent;
  if (body._s3Pointer) {
    normalizedEvent = await readNormalizedEvent(body._s3Key || `${ENRICHED_PREFIX}${correlationId}/normalized.json`);
  } else {
    normalizedEvent = body;
  }

  const validationResult = await validate(normalizedEvent, correlationId);

  if (validationResult.autoAccept) {
    await transitionToValidated(correlationId, normalizedEvent, validationResult);
    await emitDomainEvent(correlationId, "VALIDATED", normalizedEvent);
  } else {
    await transitionToPendingReview(correlationId, normalizedEvent, validationResult);
    await createHumanReviewTask(correlationId, normalizedEvent, validationResult);
    await emitDomainEvent(correlationId, "PENDING_REVIEW", normalizedEvent);
  }

  return true;
}

async function isAlreadyProcessed(correlationId) {
  try {
    const result = await ddbDoc.send(new GetCommand({
      TableName: STATE_TABLE,
      Key: { pk: `DOC#${correlationId}`, sk: "META" },
      ProjectionExpression: "#state, updatedAt",
      ExpressionAttributeNames: { "#state": "status" },
    }));

    if (!result.Item) return false;

    const terminalStates = ["VALIDATED", "REJECTED", "ARCHIVED"];
    if (terminalStates.includes(result.Item.status)) {
      return true;
    }

    return false;
  } catch (err) {
    console.error(JSON.stringify({ level: "error", message: "Idempotency check failed", correlationId, error: err.message }));
    return false;
  }
}

async function readNormalizedEvent(s3Key) {
  const response = await s3.send(new GetObjectCommand({
    Bucket: BUCKET,
    Key: s3Key,
  }));
  const body = await response.Body.transformToString();
  return JSON.parse(body);
}

async function validate(normalizedEvent, correlationId) {
  const validationErrors = [];
  const rulesApplied = [];

  if (!normalizedEvent.confidence || !normalizedEvent.confidence.byCategory) {
    validationErrors.push("Missing confidence metadata");
    return { autoAccept: false, validationErrors, rulesApplied: ["confidence_check"], rejectedFields: [] };
  }

  const confidence = normalizedEvent.confidence;
  const {
    critical: critThreshold,
    secondary: secThreshold,
    low: lowThreshold,
  } = CONFIDENCE_THRESHOLDS;

  const byCategory = confidence.byCategory;
  let autoAccept = true;
  const rejectedFields = [];

  if (byCategory.critical != null && byCategory.critical < critThreshold) {
    autoAccept = false;
    rejectedFields.push({ category: "critical", score: byCategory.critical, threshold: critThreshold });
  }
  if (byCategory.secondary != null && byCategory.secondary < secThreshold) {
    autoAccept = false;
    rejectedFields.push({ category: "secondary", score: byCategory.secondary, threshold: secThreshold });
  }
  if (byCategory.low != null && byCategory.low < lowThreshold) {
    autoAccept = false;
    rejectedFields.push({ category: "low", score: byCategory.low, threshold: lowThreshold });
  }

  rulesApplied.push("confidence_threshold");

  const extractedFields = normalizedEvent.extractedFields || {};
  const fieldKeys = Object.keys(extractedFields);
  if (fieldKeys.length > 0) {
    if (!extractedFields.document_id && !extractedFields.DocumentID) {
      validationErrors.push("Missing required field: document_id");
      autoAccept = false;
    }
    if (!extractedFields.claim_number && !extractedFields.ClaimNumber) {
      validationErrors.push("Missing required field: claim_number");
      autoAccept = false;
    }
    rulesApplied.push("required_fields");

    const fieldValues = Object.values(extractedFields);
    const emptyFields = fieldKeys.filter((k) => !extractedFields[k].value || extractedFields[k].value.trim() === "");
    if (emptyFields.length > 0) {
      validationErrors.push(`Empty value fields: ${emptyFields.join(", ")}`);
    }
    rulesApplied.push("field_completeness");
  }

  return {
    autoAccept,
    validationErrors,
    rulesApplied,
    rejectedFields,
    validatedAt: new Date().toISOString(),
    validatorVersion: "1.0.0",
  };
}

async function transitionToValidated(correlationId, normalizedEvent, validationResult) {
  await ddbDoc.send(new UpdateCommand({
    TableName: STATE_TABLE,
    Key: { pk: `DOC#${correlationId}`, sk: "META" },
    UpdateExpression: [
      "SET #state = :state",
      "updatedAt = :updatedAt",
      "validatedAt = :validatedAt",
      "validationErrors = :validationErrors",
      "rulesApplied = :rulesApplied",
      "confidenceSummary = :confidenceSummary",
      "provenance = :provenance",
      "#ttl = :ttl",
    ].join(", "),
    ExpressionAttributeNames: {
      "#state": "status",
      "#ttl": "ttl",
    },
    ExpressionAttributeValues: {
      ":state": "VALIDATED",
      ":updatedAt": new Date().toISOString(),
      ":validatedAt": validationResult.validatedAt,
      ":validationErrors": validationResult.validationErrors,
      ":rulesApplied": validationResult.rulesApplied,
      ":confidenceSummary": normalizedEvent.confidence,
      ":provenance": normalizedEvent.provenance || {},
      ":ttl": Math.floor(Date.now() / 1000) + 7776000,
    },
  }));
}

async function transitionToPendingReview(correlationId, normalizedEvent, validationResult) {
  await ddbDoc.send(new UpdateCommand({
    TableName: STATE_TABLE,
    Key: { pk: `DOC#${correlationId}`, sk: "META" },
    UpdateExpression: [
      "SET #state = :state",
      "updatedAt = :updatedAt",
      "validationErrors = :validationErrors",
      "rulesApplied = :rulesApplied",
      "rejectedFields = :rejectedFields",
      "confidenceSummary = :confidenceSummary",
      "provenance = :provenance",
      "#ttl = :ttl",
    ].join(", "),
    ExpressionAttributeNames: {
      "#state": "status",
      "#ttl": "ttl",
    },
    ExpressionAttributeValues: {
      ":state": "PENDING_REVIEW",
      ":updatedAt": new Date().toISOString(),
      ":validationErrors": validationResult.validationErrors,
      ":rulesApplied": validationResult.rulesApplied,
      ":rejectedFields": validationResult.rejectedFields,
      ":confidenceSummary": normalizedEvent.confidence,
      ":provenance": normalizedEvent.provenance || {},
      ":ttl": Math.floor(Date.now() / 1000) + 7776000,
    },
  }));
}

async function createHumanReviewTask(correlationId, normalizedEvent, validationResult) {
  const flowDefinitionArn = process.env.A2I_FLOW_DEFINITION_ARN;
  if (!flowDefinitionArn) {
    console.log(JSON.stringify({ level: "info", message: "A2I flow definition not configured, skipping human loop creation", correlationId }));
    return;
  }

  try {
    await a2i.send(new CreateHumanLoopCommand({
      HumanLoopName: `${CORRELATION_NS}-${correlationId}`,
      FlowDefinitionArn: flowDefinitionArn,
      HumanLoopInput: {
        InputContent: JSON.stringify({
          correlationId,
          taskType: "document_review",
          extractedFields: normalizedEvent.extractedFields,
          rejectedFields: validationResult.rejectedFields,
          validationErrors: validationResult.validationErrors,
          tables: normalizedEvent.tables,
          forms: normalizedEvent.forms,
          confidence: normalizedEvent.confidence,
          provenance: normalizedEvent.provenance,
        }),
      },
      DataAttributes: {
        ContentClassifiers: ["FreeOfPersonallyIdentifiableInformation"],
      },
    }));
  } catch (err) {
    console.error(JSON.stringify({ level: "error", message: "Failed to create A2I human loop", correlationId, error: err.message }));
  }
}

async function emitDomainEvent(correlationId, state, normalizedEvent) {
  const detail = {
    version: "1.0.0",
    correlationId,
    eventType: state === "VALIDATED" ? "document.validated" : "document.review_required",
    state,
    timestamp: new Date().toISOString(),
    provenance: normalizedEvent.provenance || {},
    confidence: normalizedEvent.confidence,
    metadata: {
      source: "processing-consumer",
      validatorVersion: "1.0.0",
    },
  };

  try {
    await events.send(new PutEventsCommand({
      Entries: [
        {
          EventBusName: EVENT_BUS,
          Source: "edies.processing",
          DetailType: detail.eventType,
          Detail: JSON.stringify(detail),
          Resources: [],
        },
      ],
    }));
  } catch (err) {
    console.error(JSON.stringify({ level: "error", message: "Failed to emit domain event", correlationId, eventType: detail.eventType, error: err.message }));
  }
}

async function deleteMessage(receiptHandle) {
  try {
    await sqs.send(new DeleteMessageCommand({
      QueueUrl: QUEUE_URL,
      ReceiptHandle: receiptHandle,
    }));
  } catch (err) {
    console.error(JSON.stringify({ level: "error", message: "Failed to delete message from queue", error: err.message }));
  }
}

poll().catch((err) => {
  console.error(JSON.stringify({ level: "fatal", message: "Poll loop exited", error: err.message }));
  process.exit(1);
});