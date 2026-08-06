using System.Text;
using Azure.Messaging.ServiceBus;
using CloudNative.CloudEvents;
using CloudNative.CloudEvents.SystemTextJson;

namespace Contoso.WebApp.Messaging;

public class ServiceBusEventPublisher : IEventPublisher, IAsyncDisposable
{
    private readonly ServiceBusClient _client;
    private readonly ServiceBusSender _sender;
    private static readonly JsonEventFormatter Formatter = new();

    public ServiceBusEventPublisher(ServiceBusClient client)
    {
        _client = client;
        _sender = client.CreateSender("domain-events");
    }

    public async Task PublishAsync(CloudEvent cloudEvent, CancellationToken cancellationToken = default)
    {
        var formatter = new JsonEventFormatter();
        var binaryData = formatter.EncodeStructuredModeMessage(cloudEvent, out var contentType);

        var message = new ServiceBusMessage(binaryData)
        {
            MessageId = cloudEvent.Id,
            Subject = cloudEvent.Type,
            ContentType = contentType.ToString(),
        };

        await _sender.SendMessageAsync(message, cancellationToken);
    }

    public async ValueTask DisposeAsync()
    {
        await _sender.DisposeAsync();
        await _client.DisposeAsync();
    }
}