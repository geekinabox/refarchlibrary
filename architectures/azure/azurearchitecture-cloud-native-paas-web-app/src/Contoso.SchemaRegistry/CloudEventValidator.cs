using CloudNative.CloudEvents;
using Json.Schema;
using System.Text.Json;

namespace Contoso.SchemaRegistry;

public class CloudEventValidator
{
    private readonly Dictionary<string, JsonSchema> _schemas = new();

    public void RegisterSchema(string eventType, JsonSchema schema)
    {
        _schemas[eventType] = schema;
    }

    public bool Validate(CloudEvent cloudEvent, out IReadOnlyList<string> errors)
    {
        errors = Array.Empty<string>();

        if (string.IsNullOrEmpty(cloudEvent.Type))
        {
            errors = new[] { "CloudEvent type is required" };
            return false;
        }

        if (cloudEvent.Data == null)
        {
            errors = new[] { "CloudEvent data is required" };
            return false;
        }

        if (_schemas.TryGetValue(cloudEvent.Type, out var schema))
        {
            var dataJson = JsonSerializer.SerializeToDocument(cloudEvent.Data);
            var result = schema.Evaluate(dataJson.RootElement);
            if (!result.IsValid)
            {
                errors = result.Errors?.Select(e => $"{e.InstanceLocation}: {e.ErrorMessage}").ToList()
                    ?? Array.Empty<string>();
                return false;
            }
        }

        return true;
    }

    public static CloudEventValidator CreateDefault()
    {
        var validator = new CloudEventValidator();

        var profileUpdatedSchema = new JsonSchemaBuilder()
            .Type(SchemaValueType.Object)
            .Properties(
                ("userId", new JsonSchemaBuilder().Type(SchemaValueType.String).MinLength(1)),
                ("changes", new JsonSchemaBuilder()
                    .Type(SchemaValueType.Array)
                    .Items(new JsonSchemaBuilder().Type(SchemaValueType.String)))
            )
            .Required(new[] { "userId" })
            .Build();

        validator.RegisterSchema("com.contoso.user.profile_updated", profileUpdatedSchema);

        return validator;
    }
}