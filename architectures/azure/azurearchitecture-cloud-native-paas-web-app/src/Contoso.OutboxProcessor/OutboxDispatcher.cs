using Azure.Identity;
using Azure.Messaging.ServiceBus;
using CloudNative.CloudEvents;
using CloudNative.CloudEvents.SystemTextJson;
using Microsoft.Azure.Cosmos;
using Microsoft.Extensions.Hosting;
using System.Text;

namespace Contoso.OutboxProcessor;

public class OutboxDispatcher : BackgroundService
{
    private readonly string _cosmosEndpoint;
    private readonly string _databaseName;
    private readonly string _serviceBusNamespace;
    private readonly string _outboxQueueName;
    private static readonly JsonEventFormatter CloudEventFormatter = new();

    public OutboxDispatcher(IConfiguration configuration)
    {
        _cosmosEndpoint = configuration["CosmosDb:Endpoint"]
            ?? throw new InvalidOperationException("CosmosDb:Endpoint is required");
        _databaseName = configuration["CosmosDb:DatabaseName"] ?? "refarchdb";
        var ns = configuration["ServiceBus:Namespace"]
            ?? throw new InvalidOperationException("ServiceBus:Namespace is required");
        _serviceBusNamespace = $"{ns}.servicebus.windows.net";
        _outboxQueueName = configuration["ServiceBus:OutboxQueueName"] ?? "outbox";
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        var credential = new DefaultAzureCredential();

        var cosmosClient = new CosmosClient(_cosmosEndpoint, credential);
        var container = cosmosClient.GetContainer(_databaseName, "outbox");

        await using var serviceBusClient = new ServiceBusClient(_serviceBusNamespace, credential);
        var sender = serviceBusClient.CreateSender(_outboxQueueName);

        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                var query = new QueryDefinition(
                    "SELECT TOP 10 * FROM c WHERE c.status = 'pending' ORDER BY c.createdAt");

                var iterator = container.GetItemQueryIterator<OutboxRecord>(query);
                var batch = new List<OutboxRecord>();

                while (iterator.HasMoreResults)
                {
                    var response = await iterator.ReadNextAsync(stoppingToken);
                    batch.AddRange(response);
                }

                foreach (var record in batch)
                {
                    try
                    {
                        var message = new ServiceBusMessage(Encoding.UTF8.GetBytes(record.Payload))
                        {
                            MessageId = record.Id,
                            Subject = record.AggregateId,
                            ContentType = "application/cloudevents+json"
                        };

                        await sender.SendMessageAsync(message, stoppingToken);

                        record.Status = "published";
                        record.LastAttemptAt = DateTime.UtcNow;
                    }
                    catch
                    {
                        record.Status = "failed";
                        record.LastAttemptAt = DateTime.UtcNow;
                        record.RetryCount++;
                    }

                    await container.ReplaceItemAsync(
                        record,
                        record.Id,
                        new PartitionKey(record.AggregateId),
                        cancellationToken: stoppingToken);
                }
            }
            catch (Exception ex)
            {
                Console.Error.WriteLine($"Outbox dispatch error: {ex.Message}");
            }

            await Task.Delay(TimeSpan.FromSeconds(5), stoppingToken);
        }
    }
}

public class OutboxRecord
{
    public string Id { get; set; } = string.Empty;
    public string AggregateId { get; set; } = string.Empty;
    public string EventType { get; set; } = string.Empty;
    public string Payload { get; set; } = string.Empty;
    public string Status { get; set; } = "pending";
    public int RetryCount { get; set; }
    public DateTime? LastAttemptAt { get; set; }
}

public static class Program
{
    public static async Task Main(string[] args)
    {
        var host = Host.CreateDefaultBuilder(args)
            .ConfigureServices((context, services) =>
            {
                services.AddHostedService<OutboxDispatcher>();
            })
            .Build();

        await host.RunAsync();
    }
}