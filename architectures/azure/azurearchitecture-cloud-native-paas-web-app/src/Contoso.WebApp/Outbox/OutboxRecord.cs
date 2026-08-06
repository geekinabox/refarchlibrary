using System.Text.Json.Serialization;

namespace Contoso.WebApp.Outbox;

public class OutboxRecord
{
    [JsonPropertyName("id")]
    public string Id { get; set; } = Guid.NewGuid().ToString();

    [JsonPropertyName("aggregateId")]
    public string AggregateId { get; set; } = string.Empty;

    [JsonPropertyName("eventType")]
    public string EventType { get; set; } = string.Empty;

    [JsonPropertyName("payload")]
    public string Payload { get; set; } = string.Empty;

    [JsonPropertyName("status")]
    public string Status { get; set; } = "pending";

    [JsonPropertyName("retryCount")]
    public int RetryCount { get; set; }

    [JsonPropertyName("createdAt")]
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

    [JsonPropertyName("lastAttemptAt")]
    public DateTime? LastAttemptAt { get; set; }

    [JsonPropertyName("ttl")]
    public int Ttl { get; set; } = 86400;
}