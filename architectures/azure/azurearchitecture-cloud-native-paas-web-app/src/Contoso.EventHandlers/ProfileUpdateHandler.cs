using Azure.Identity;
using Azure.Messaging.ServiceBus;
using CloudNative.CloudEvents;
using CloudNative.CloudEvents.SystemTextJson;
using Contoso.SchemaRegistry;
using Microsoft.Extensions.Hosting;
using System.Text;

namespace Contoso.EventHandlers;

public class ProfileUpdateHandler : BackgroundService
{
    private readonly string _serviceBusNamespace;
    private readonly string _queueName;
    private readonly CloudEventValidator _validator;
    private static readonly JsonEventFormatter CloudEventFormatter = new();

    public ProfileUpdateHandler(IConfiguration configuration)
    {
        var ns = configuration["ServiceBus:Namespace"]
            ?? throw new InvalidOperationException("ServiceBus:Namespace is required");
        _serviceBusNamespace = $"{ns}.servicebus.windows.net";
        _queueName = configuration["ServiceBus:DomainEventsQueueName"] ?? "domain-events";
        _validator = CloudEventValidator.CreateDefault();
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        var credential = new DefaultAzureCredential();

        await using var client = new ServiceBusClient(_serviceBusNamespace, credential);
        var receiver = client.CreateReceiver(_queueName, new ServiceBusReceiverOptions
        {
            ReceiveMode = ServiceBusReceiveMode.PeekLock
        });

        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                var message = await receiver.ReceiveMessageAsync(
                    maxWaitTime: TimeSpan.FromSeconds(10),
                    cancellationToken: stoppingToken);

                if (message == null)
                {
                    await Task.Delay(1000, stoppingToken);
                    continue;
                }

                var json = Encoding.UTF8.GetString(message.Body);
                var cloudEvent = CloudEventFormatter.DecodeStructuredModeMessage(
                    new MemoryStream(Encoding.UTF8.GetBytes(json)),
                    new System.Net.Mime.ContentType("application/cloudevents+json"),
                    null);

                if (!_validator.Validate(cloudEvent!, out var errors))
                {
                    Console.Error.WriteLine($"Invalid event {message.MessageId}: {string.Join(", ", errors)}");
                    await receiver.DeadLetterAsync(message, deadLetterReason: "SchemaValidationFailed");
                    continue;
                }

                Console.WriteLine($"Processing event: {cloudEvent!.Type} id={cloudEvent.Id}");

                await receiver.CompleteMessageAsync(message, stoppingToken);
            }
            catch (Exception ex)
            {
                Console.Error.WriteLine($"Handler error: {ex.Message}");
            }
        }
    }
}

public static class Program
{
    public static async Task Main(string[] args)
    {
        var host = Host.CreateDefaultBuilder(args)
            .ConfigureServices((context, services) =>
            {
                services.AddHostedService<ProfileUpdateHandler>();
            })
            .Build();

        await host.RunAsync();
    }
}