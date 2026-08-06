using Contoso.WebApp.Auth;
using Contoso.WebApp.Data;
using Contoso.WebApp.Health;
using Contoso.WebApp.Messaging;
using Contoso.WebApp.Outbox;
using Contoso.WebApp.Session;
using Azure.Identity;
using Azure.Messaging.ServiceBus;
using Microsoft.Azure.Cosmos;
using StackExchange.Redis;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddApplicationInsightsTelemetry();

builder.Services.AddHealthChecks()
    .AddCheck<ReadyHealthCheck>("ready");

builder.Services.AddEntraIdAuthentication(builder.Configuration);

builder.Services.AddAuthorization();

var cosmosEndpoint = builder.Configuration["CosmosDb:Endpoint"]
    ?? throw new InvalidOperationException("CosmosDb:Endpoint is not configured");
var cosmosDatabaseName = builder.Configuration["CosmosDb:DatabaseName"]
    ?? throw new InvalidOperationException("CosmosDb:DatabaseName is not configured");

builder.Services.AddSingleton(_ =>
{
    return new CosmosClient(
        accountEndpoint: cosmosEndpoint,
        tokenCredential: new DefaultAzureCredential(),
        clientOptions: new CosmosClientOptions
        {
            SerializerOptions = new CosmosSerializationOptions
            {
                PropertyNamingPolicy = CosmosPropertyNamingPolicy.CamelCase
            },
            ApplicationName = "Contoso.WebApp",
            ConnectionMode = ConnectionMode.Direct
        });
});

builder.Services.AddSingleton<IUserProfileRepository>(sp =>
{
    var client = sp.GetRequiredService<CosmosClient>();
    return new CosmosUserProfileRepository(client, cosmosDatabaseName);
});

var sbNamespace = builder.Configuration["ServiceBus:Namespace"];
if (!string.IsNullOrEmpty(sbNamespace))
{
    builder.Services.AddSingleton(_ =>
    {
        var fullyQualifiedNamespace = $"{sbNamespace}.servicebus.windows.net";
        return new ServiceBusClient(
            fullyQualifiedNamespace: fullyQualifiedNamespace,
            credential: new DefaultAzureCredential());
    });

    builder.Services.AddSingleton<IEventPublisher, ServiceBusEventPublisher>();
}

var redisConnectionString = builder.Configuration.GetConnectionString("RedisConnection");
if (!string.IsNullOrEmpty(redisConnectionString))
{
    builder.Services.AddSingleton<IConnectionMultiplexer>(_ =>
        ConnectionMultiplexer.Connect(redisConnectionString));

    builder.Services.AddSingleton<RedisSessionStore>();
}

builder.Services.AddSingleton<TransactionalOutbox>();

builder.Services.AddControllers();

var app = builder.Build();

app.UseAuthentication();
app.UseAuthorization();

app.MapHealthChecks("/health/ready");
app.MapControllers();

app.Run();