using Microsoft.Azure.Cosmos;
using System.Net;

namespace Contoso.WebApp.Outbox;

public class CosmosOutboxRepository : IOutboxRepository
{
    private readonly Container _container;

    public CosmosOutboxRepository(CosmosClient client, string databaseName)
    {
        _container = client.GetContainer(databaseName, "outbox");
    }

    public async Task AppendAsync(OutboxRecord record, CancellationToken cancellationToken = default)
    {
        await _container.CreateItemAsync(
            record,
            new PartitionKey(record.AggregateId),
            cancellationToken: cancellationToken);
    }

    public async Task<IReadOnlyList<OutboxRecord>> GetPendingAsync(
        int batchSize = 10,
        CancellationToken cancellationToken = default)
    {
        var query = new QueryDefinition(
            "SELECT TOP @batchSize * FROM c WHERE c.status = 'pending' ORDER BY c.createdAt")
            .WithParameter("@batchSize", batchSize);

        var iterator = _container.GetItemQueryIterator<OutboxRecord>(query);
        var results = new List<OutboxRecord>();

        while (iterator.HasMoreResults)
        {
            var response = await iterator.ReadNextAsync(cancellationToken);
            results.AddRange(response);
        }

        return results;
    }

    public async Task MarkPublishedAsync(string id, CancellationToken cancellationToken = default)
    {
        try
        {
            var record = await _container.ReadItemAsync<OutboxRecord>(
                id,
                new PartitionKey(id),
                cancellationToken: cancellationToken);

            record.Resource.Status = "published";
            record.Resource.LastAttemptAt = DateTime.UtcNow;

            await _container.ReplaceItemAsync(
                record.Resource,
                id,
                new PartitionKey(id),
                cancellationToken: cancellationToken);
        }
        catch (CosmosException ex) when (ex.StatusCode == HttpStatusCode.NotFound)
        {
        }
    }

    public async Task MarkFailedAsync(string id, CancellationToken cancellationToken = default)
    {
        try
        {
            var record = await _container.ReadItemAsync<OutboxRecord>(
                id,
                new PartitionKey(id),
                cancellationToken: cancellationToken);

            record.Resource.Status = "failed";
            record.Resource.LastAttemptAt = DateTime.UtcNow;
            record.Resource.RetryCount++;

            await _container.ReplaceItemAsync(
                record.Resource,
                id,
                new PartitionKey(id),
                cancellationToken: cancellationToken);
        }
        catch (CosmosException ex) when (ex.StatusCode == HttpStatusCode.NotFound)
        {
        }
    }
}