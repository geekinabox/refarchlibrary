using CloudNative.CloudEvents;

namespace Contoso.WebApp.Messaging;

public interface IEventPublisher
{
    Task PublishAsync(CloudEvent cloudEvent, CancellationToken cancellationToken = default);
}