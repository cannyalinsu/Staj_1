using System.Text.Json;
using System.Text.Json.Serialization;

namespace Mizan.Api.Endpoints;

/// <summary>
/// Enum'ları yalnız tam camelCase adıyla okur/yazar (Flutter'daki adlar: receipt, eInvoice...).
/// Hazır <see cref="JsonStringEnumConverter"/> "receipt, eInvoice" gibi virgüllü değeri bit birleşimi
/// sayıp başka bir değere çevirir; burada sayı da birleşim de reddedilir (400).
/// </summary>
public sealed class StrictEnumConverter : JsonConverterFactory
{
    public override bool CanConvert(Type typeToConvert) => typeToConvert.IsEnum;

    public override JsonConverter CreateConverter(Type typeToConvert, JsonSerializerOptions options) =>
        (JsonConverter)Activator.CreateInstance(typeof(Converter<>).MakeGenericType(typeToConvert))!;

    private sealed class Converter<T> : JsonConverter<T> where T : struct, Enum
    {
        private static readonly Dictionary<string, T> ByName =
            Enum.GetValues<T>().ToDictionary(v => JsonNamingPolicy.CamelCase.ConvertName(v.ToString()), StringComparer.Ordinal);

        private static readonly Dictionary<T, string> Names = ByName.ToDictionary(p => p.Value, p => p.Key);

        public override T Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options) =>
            reader.TokenType == JsonTokenType.String && ByName.TryGetValue(reader.GetString()!, out var value)
                ? value
                : throw new JsonException($"Bilinmeyen {typeof(T).Name} değeri.");

        public override void Write(Utf8JsonWriter writer, T value, JsonSerializerOptions options) =>
            writer.WriteStringValue(Names.TryGetValue(value, out var name) ? name : throw new JsonException($"Tanımsız {typeof(T).Name} değeri."));
    }
}
