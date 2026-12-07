using System.Buffers.Binary;
using System.IO.Compression;
using System.Text;

namespace Mizan.Tests.Shared;

/// <summary>Yüklenebilen belge dosyalarının küçük, yapısı gerçek örnekleri.</summary>
internal static class TestFiles
{
    /// <summary>2×2 gri PNG; istenirse metin (konum) ve EXIF parçası taşır.</summary>
    public static byte[] Png(bool withMetadata = true)
    {
        byte[] ihdr = [0, 0, 0, 2, 0, 0, 0, 2, 8, 0, 0, 0, 0];
        using var raw = new MemoryStream();
        using (var z = new ZLibStream(raw, CompressionLevel.Optimal, leaveOpen: true))
            z.Write([0, 0x10, 0x20, 0, 0x30, 0x40]);   // her satır: süzgeç baytı + 2 piksel
        return
        [
            0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
            .. Chunk("IHDR", ihdr),
            .. withMetadata ? Chunk("tEXt", "Comment\0GPS 41.0082N 28.9784E"u8.ToArray()) : [],
            .. withMetadata ? Chunk("eXIf", "MM\0*GPS"u8.ToArray()) : [],
            .. Chunk("IDAT", raw.ToArray()),
            .. Chunk("IEND", []),
        ];
    }

    public static byte[] Chunk(string type, byte[] data)
    {
        var typeBytes = Encoding.ASCII.GetBytes(type);
        var result = new byte[12 + data.Length];
        BinaryPrimitives.WriteUInt32BigEndian(result, (uint)data.Length);
        typeBytes.CopyTo(result, 4);
        data.CopyTo(result, 8);
        BinaryPrimitives.WriteUInt32BigEndian(result.AsSpan(8 + data.Length), Crc([.. typeBytes, .. data]));
        return result;
    }

    private static uint Crc(byte[] bytes)
    {
        var crc = 0xFFFFFFFFu;
        foreach (var b in bytes)
        {
            crc ^= b;
            for (var k = 0; k < 8; k++) crc = (crc & 1) != 0 ? 0xEDB88320u ^ (crc >> 1) : crc >> 1;
        }
        return crc ^ 0xFFFFFFFFu;
    }

    /// <summary>Tek sayfalık, metin katmanlı küçük PDF; <paramref name="extra"/> sözlüğe eklenir.</summary>
    public static byte[] Pdf(string extra = "") => Encoding.ASCII.GetBytes(
        "%PDF-1.4\n1 0 obj << /Type /Catalog /Pages 2 0 R " + extra + " >> endobj\n" +
        "2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj\n" +
        "3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] >> endobj\n" +
        "trailer << /Root 1 0 R >>\n%%EOF\n");

    /// <summary>Tek sayfalı, xref tablosu doğru PDF; sayfa içeriği verilen süzgeç sözlüğü ve akış baytlarıyla.</summary>
    public static byte[] PdfWithContent(string filter, byte[] content)
    {
        const string nl = "\n";
        using var o = new MemoryStream();
        var offsets = new List<long>();
        void W(string t) => o.Write(Encoding.ASCII.GetBytes(t));
        W("%PDF-1.7" + nl);
        offsets.Add(o.Position); W("1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj" + nl);
        offsets.Add(o.Position); W("2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj" + nl);
        offsets.Add(o.Position); W("3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Contents 4 0 R >> endobj" + nl);
        offsets.Add(o.Position); W($"4 0 obj << /Length {content.Length} {filter} >>{nl}stream{nl}"); o.Write(content); W($"{nl}endstream{nl}endobj{nl}");
        var xref = o.Position;
        W($"xref{nl}0 {offsets.Count + 1}{nl}0000000000 65535 f\r{nl}");
        foreach (var off in offsets) W($"{off:D10} 00000 n\r{nl}");
        W($"trailer << /Size {offsets.Count + 1} /Root 1 0 R >>{nl}startxref{nl}{xref}{nl}%%EOF{nl}");
        return o.ToArray();
    }

    /// <summary>Zlib ile sıkıştırır; <paramref name="header"/> verilirse ilk iki bayt onunla değişir (0x78 dışı başlık).</summary>
    public static byte[] Zlib(byte[] data, (byte Cmf, byte Flg)? header = null)
    {
        using var o = new MemoryStream();
        using (var z = new ZLibStream(o, CompressionLevel.Optimal, leaveOpen: true)) z.Write(data);
        var bytes = o.ToArray();
        if (header is { } h) (bytes[0], bytes[1]) = (h.Cmf, h.Flg);
        return bytes;
    }

    /// <summary>En küçük UBL-TR faturası.</summary>
    public static byte[] Ubl(string body = "<cbc:ID>ABC2026000000001</cbc:ID>") => Encoding.UTF8.GetBytes(
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" +
        "<Invoice xmlns=\"urn:oasis:names:specification:ubl:schema:xsd:Invoice-2\" " +
        "xmlns:cbc=\"urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2\" " +
        "xmlns:cac=\"urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2\">" + body + "</Invoice>");
}
