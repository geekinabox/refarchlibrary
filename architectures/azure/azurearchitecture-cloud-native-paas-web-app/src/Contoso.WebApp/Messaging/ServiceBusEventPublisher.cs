using Azure.Messaging.ServiceBus;
using CloudNative.CloudEvents;
using CloudNative.CloudEvents.SystemTextJson;
using System.Text;

namespace Contoso.WebApp.Messaging;

public class ServiceBusEventPublisher : IEventPublisher, IAsyncDisposable
{
    private readonly ServiceBusSender _sender;
    private static readonly JsonEventFormatter CloudEventFormatter = new();

    public ServiceBusEventPublisher(ServiceBusClient client, IConfiguration configuration)
    {
        var queueName = configuration["ServiceBus:DomainEventsQueueName"] ?? "domain-events";
        _sender = client.CreateSender(queueName);
    }

    public async Task PublishAsync(CloudEvent cloudEvent, CancellationToken cancellationToken = default)
    {
        var json = cloudEvent.Serialize(CloudEventFormatter);
        var message = new ServiceBusMessage(Encoding.UTF8.GetBytes(json))
        {
            MessageId = cloudEvent.Id,
            Subject = cloudEvent.Subject,
            ContentType = "application/cloudevents+json"
        };

        await _sender.SendMessageAsync(message, cancellationToken);
    }

    public async ValueTask DisposeAsync()
    {
        await _sender.DisposeAsync();
    }
}