using Azure.Identity;
using Azure.Messaging.ServiceBus;
using Azure.Storage.Blobs;
using Azure.Storage.Blobs.Models;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using System.Text;

namespace Contoso.DLQProcessor;

public class DLQProcessorService : BackgroundService
{
    private readonly string _namespace;
    private readonly string _domainEventsDlq;
    private readonly string _outboxDlq;
    private readonly BlobContainerClient _dlqContainer;
    private readonly ILogger<DLQProcessorService> _logger;

    public DLQProcessorService(
        string serviceBusNamespace,
        string domainEventsDlq,
        string outboxDlq,
        BlobContainerClient dlqContainer,
        ILogger<DLQProcessorService> logger)
    {
        _namespace = serviceBusNamespace;
        _domainEventsDlq = domainEventsDlq;
        _outboxDlq = outboxDlq;
        _dlqContainer = dlqContainer;
        _logger = logger;
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        _logger.LogInformation("DLQ Processor starting. Namespace: {Namespace}", _namespace);

        var credential = new DefaultAzureCredential();

        await using var client = new ServiceBusClient(_namespace, credential);

        var processorTasks = new[]
        {
            ProcessQueueDlqAsync(client, _domainEventsDlq, "domain-events", stoppingToken),
            ProcessQueueDlqAsync(client, _outboxDlq, "outbox", stoppingToken),
            MonitorStorageDlqAsync(stoppingToken),
        };

        await Task.WhenAll(processorTasks);
    }

    private async Task ProcessQueueDlqAsync(
        ServiceBusClient client, string dlqPath, string sourceName,
        CancellationToken stoppingToken)
    {
        var receiver = client.CreateReceiver(dlqPath, new ServiceBusReceiverOptions
        {
            ReceiveMode = ServiceBusReceiveMode.PeekLock,
        });

        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                var messages = await receiver.ReceiveMessagesAsync(
                    maxMessages: 10,
                    maxWaitTime: TimeSpan.FromSeconds(30),
                    cancellationToken: stoppingToken);

                if (messages == null || messages.Count == 0)
                {
                    await Task.Delay(TimeSpan.FromSeconds(10), stoppingToken);
                    continue;
                }

                foreach (var message in messages)
                {
                    var dlqReason = message.ApplicationProperties.TryGetValue("DeadLetterReason", out var reason)
                        ? reason?.ToString() : "unknown";
                    var dlqDescription = message.ApplicationProperties.TryGetValue("DeadLetterErrorDescription", out var desc)
                        ? desc?.ToString() : "";

                    _logger.LogWarning(
                        "DLQ message from {Source}: Id={MessageId}, Reason={DlqReason}, Description={DlqDescription}",
                        sourceName, message.MessageId, dlqReason, dlqDescription);

                    var blobName = $"{sourceName}/{DateTime.UtcNow:yyyy/MM/dd}/{message.MessageId}.json";
                    var blobClient = _dlqContainer.GetBlobClient(blobName);

                    var blobContent = new BinaryData(new
                    {
                        MessageId = message.MessageId,
                        Source = sourceName,
                        DeadLetterReason = dlqReason,
                        DeadLetterDescription = dlqDescription,
                        EnqueuedTime = message.EnqueuedTime,
                        Body = Encoding.UTF8.GetString(message.Body),
                        Properties = message.ApplicationProperties.ToDictionary(k => k.Key, v => v.Value?.ToString()),
                    }.ToString() ?? "");

                    await blobClient.UploadAsync(blobContent, cancellationToken: stoppingToken);
                    await receiver.CompleteMessageAsync(message, stoppingToken);

                    _logger.LogInformation(
                        "DLQ message {MessageId} archived to blob {BlobName}",
                        message.MessageId, blobName);
                }
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                break;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error processing DLQ for {Source}", sourceName);
                await Task.Delay(TimeSpan.FromSeconds(5), stoppingToken);
            }
        }
    }

    private async Task MonitorStorageDlqAsync(CancellationToken stoppingToken)
    {
        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                await foreach (var blob in _dlqContainer.GetBlobsAsync(
                    traits: BlobTraits.None,
                    prefix: "event-grid/",
                    cancellationToken: stoppingToken))
                {
                    _logger.LogInformation(
                        "Event Grid DLQ blob: {BlobName}, Size: {Size} bytes, LastModified: {LastModified}",
                        blob.Name, blob.Properties.ContentLength, blob.Properties.LastModified);
                }
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                break;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error monitoring Event Grid DLQ storage");
            }

            await Task.Delay(TimeSpan.FromMinutes(5), stoppingToken);
        }
    }
}