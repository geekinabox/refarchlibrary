// Validation Lambda stub — Phase 2 implementation
// Will perform: magic-byte/MIME verification, size/page-count bounds,
// duplicate detection by content hash, correlation ID minting.

exports.handler = async (event) => {
  console.log("Validation Lambda invoked", JSON.stringify(event, null, 2));

  if (event.quarantine) {
    console.log(`Quarantine request for s3://${event.bucket}/${event.key}`);
    return { statusCode: 202, body: JSON.stringify({ status: "quarantined" }) };
  }

  const record = event.Records?.[0];
  if (!record) {
    console.log("No S3 event record found — checking EventBridge event");
    return handleEventBridgeEvent(event);
  }

  return {
    statusCode: 200,
    body: JSON.stringify({ status: "received", message: "Validation Lambda stub — Phase 2" }),
  };
};

function handleEventBridgeEvent(event) {
  if (event.source === "aws.s3" && event["detail-type"] === "Object Created") {
    const detail = event.detail;
    console.log(`Object created: s3://${detail.bucket.name}/${detail.object.key}`);
    console.log(`Size: ${detail.object.size}, ETag: ${detail.object.etag}`);
  }

  return {
    statusCode: 200,
    body: JSON.stringify({ status: "received" }),
  };
}