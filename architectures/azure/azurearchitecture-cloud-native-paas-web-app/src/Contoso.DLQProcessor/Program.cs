using Azure.Identity;
using Azure.Storage.Blobs;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.DependencyInjection;

var host = Host.CreateDefaultBuilder(args)
    .ConfigureServices((context, services) =>
    {
        var sbNamespace = context.Configuration["ServiceBus:Namespace"]
            ?? throw new InvalidOperationException("ServiceBus:Namespace is required");
        var dlqQueueName = context.Configuration["ServiceBus:DLQQueueName"] ?? "domain-events/$DeadLetterQueue";
        var outboxDlqQueueName = context.Configuration["ServiceBus:OutboxDLQQueueName"] ?? "outbox/$DeadLetterQueue";
        var dlqStorageConnection = context.Configuration["DLQStorage:ConnectionString"];
        var dlqContainerName = context.Configuration["DLQStorage:ContainerName"] ?? "dead-letter-events";

        var credential = new DefaultAzureCredential();
        var fullyQualifiedNamespace = $"{sbNamespace}.servicebus.windows.net";

        services.AddSingleton(_ => new BlobServiceClient(
            new Uri(dlqStorageConnection ?? "https://placeholder.blob.core.windows.net"),
            credential));

        services.AddSingleton(sp =>
        {
            var blobClient = sp.GetRequiredService<BlobServiceClient>();
            return blobClient.GetBlobContainerClient(dlqContainerName);
        });

        services.AddHostedService(sp =>
            ActivatorUtilities.CreateInstance<DLQProcessorService>(sp,
                fullyQualifiedNamespace,
                dlqQueueName,
                outboxDlqQueueName));
    })
    .Build();

await host.RunAsync();