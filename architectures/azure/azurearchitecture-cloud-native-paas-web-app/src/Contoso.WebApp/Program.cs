using Contoso.WebApp.Auth;
using Contoso.WebApp.Data;
using Contoso.WebApp.Health;
using Contoso.WebApp.Messaging;
using Contoso.WebApp.Middleware;
using Contoso.WebApp.Outbox;
using Contoso.WebApp.Resilience;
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

var cosmosClient = new CosmosClient(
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

builder.Services.AddSingleton(cosmosClient);

var cosmosWrapper = new ResilientCosmosClient(cosmosClient, ResiliencePolicies.CosmosPipeline);
builder.Services.AddSingleton<ICosmosClientWrapper>(cosmosWrapper);

builder.Services.AddSingleton<IUserProfileRepository>(sp =>
{
    var wrapper = sp.GetRequiredService<ICosmosClientWrapper>();
    return new CosmosUserProfileRepository(wrapper.InnerClient, cosmosDatabaseName);
});

var sbNamespace = builder.Configuration["ServiceBus:Namespace"];
if (!string.IsNullOrEmpty(sbNamespace))
{
    var fullyQualifiedNamespace = $"{sbNamespace}.servicebus.windows.net";
    var sbClient = new ServiceBusClient(
        fullyQualifiedNamespace: fullyQualifiedNamespace,
        credential: new DefaultAzureCredential());

    builder.Services.AddSingleton(sbClient);

    var innerPublisher = new ServiceBusEventPublisher(sbClient);
    var resilientPublisher = new ResilientServiceBusPublisher(innerPublisher, ResiliencePolicies.ServiceBusPipeline);
    builder.Services.AddSingleton<IEventPublisher>(resilientPublisher);
}

var redisConnectionString = builder.Configuration.GetConnectionString("RedisConnection");
if (!string.IsNullOrEmpty(redisConnectionString))
{
    var multiplexer = ConnectionMultiplexer.Connect(redisConnectionString);
    builder.Services.AddSingleton<IConnectionMultiplexer>(multiplexer);

    var redisStore = new RedisSessionStore(multiplexer);
    var resilientRedis = new ResilientRedisSessionStore(
        redisStore,
        ResiliencePolicies.RedisPipeline,
        builder.Services.BuildServiceProvider().GetRequiredService<ILogger<ResilientRedisSessionStore>>());
    builder.Services.AddSingleton(resilientRedis);
}

builder.Services.AddSingleton<TransactionalOutbox>();

builder.Services.AddControllers();

var app = builder.Build();

app.UseTraceparentPropagation();

app.UseStructuredLogging();

app.UseAuthentication();
app.UseAuthorization();

app.MapHealthChecks("/health/ready");
app.MapControllers();

app.Run();