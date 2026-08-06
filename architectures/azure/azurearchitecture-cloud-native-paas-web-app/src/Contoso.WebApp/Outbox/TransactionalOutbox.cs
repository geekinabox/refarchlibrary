using CloudNative.CloudEvents;
using CloudNative.CloudEvents.SystemTextJson;
using Contoso.WebApp.Data;
using Contoso.WebApp.Messaging;
using Contoso.WebApp.Outbox;
using Microsoft.Azure.Cosmos;

namespace Contoso.WebApp.Outbox;

public class TransactionalOutbox
{
    private readonly CosmosClient _cosmosClient;
    private readonly IEventPublisher _eventPublisher;
    private readonly string _databaseName;
    private static readonly JsonEventFormatter CloudEventFormatter = new();

    public TransactionalOutbox(CosmosClient cosmosClient, IEventPublisher eventPublisher, IConfiguration configuration)
    {
        _cosmosClient = cosmosClient;
        _eventPublisher = eventPublisher;
        _databaseName = configuration["CosmosDb:DatabaseName"]
            ?? throw new InvalidOperationException("CosmosDb:DatabaseName is not configured");
    }

    public async Task SaveAndPublishAsync<T>(
        Func<Task<UserProfile>> saveAction,
        string eventType,
        string aggregateId,
        object eventData,
        CancellationToken cancellationToken = default)
    {
        var profile = await saveAction();

        var cloudEvent = new CloudEvent
        {
            Id = Guid.NewGuid().ToString(),
            Type = eventType,
            Source = new Uri($"/profiles/{aggregateId}", UriKind.Relative),
            Time = DateTimeOffset.UtcNow,
            DataContentType = "application/json",
            Data = eventData,
            Subject = aggregateId
        };

        var outboxRecord = new OutboxRecord
        {
            AggregateId = aggregateId,
            EventType = eventType,
            Payload = cloudEvent.Serialize(CloudEventFormatter)
        };

        var container = _cosmosClient.GetContainer(_databaseName, "outbox");
        await container.CreateItemAsync(
            outboxRecord,
            new PartitionKey(aggregateId),
            cancellationToken: cancellationToken);

        try
        {
            await _eventPublisher.PublishAsync(cloudEvent, cancellationToken);
            outboxRecord.Status = "published";
            outboxRecord.LastAttemptAt = DateTime.UtcNow;
            await container.ReplaceItemAsync(
                outboxRecord,
                outboxRecord.Id,
                new PartitionKey(aggregateId),
                cancellationToken: cancellationToken);
        }
        catch
        {
            outboxRecord.Status = "pending";
            outboxRecord.LastAttemptAt = DateTime.UtcNow;
            await container.ReplaceItemAsync(
                outboxRecord,
                outboxRecord.Id,
                new PartitionKey(aggregateId),
                cancellationToken: cancellationToken);
        }
    }
}