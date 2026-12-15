using System.IO.Compression;
using Mizan.Domain.Documents;
using Mizan.Tests.Shared;

namespace Mizan.Domain.Tests;

// Toplu e-Fatura yüklemesi: XML ve zip açılır, sınırlar tüm yüklemede ortak, girdi adı yalnız gösterilir.
public class InvoiceBatchTests
{
    private static List<BatchItem> Expand(InvoiceBatch batch, string name, byte[] data) =>
        [.. batch.Expand(name, new MemoryStream(data, writable: false))];

    [Fact]
    public void XmlVeZipIcindekiXmlAcilirDigerleriAtlanir()
    {
        var batch = new InvoiceBatch();
        var xml = TestFiles.Ubl();
        var zip = TestFiles.Zip(
            ("2026/kasim/a.xml", xml), ("b.XML", xml), ("c.html", "<html/>"u8.ToArray()), ("ic.zip", TestFiles.Zip(("d.xml", xml))));

        var single = Assert.Single(Expand(batch, "tek.xml", xml));
        var inner = Expand(batch, "indirme.zip", zip);
        var other = Expand(batch, "fis.pdf", TestFiles.Pdf());

        Assert.Equal("tek.xml", single.Name);
        Assert.Equal(xml, single.Data);
        Assert.Equal(["indirme.zip / a.xml", "indirme.zip / b.XML"], inner.Select(i => i.Name));
        Assert.All(inner, i => Assert.Equal(xml, i.Data));
        Assert.Empty(other);
        // HTML, zip içindeki zip ve PDF atlanır.
        Assert.Equal(3, batch.Skipped);
        Assert.False(batch.Truncated);
    }

    [Fact]
    public void GirdiAdindanYalnizDosyaAdiGosterilir()
    {
        var batch = new InvoiceBatch();
        var item = Assert.Single(Expand(batch, @"C:\kullanici\indirme.zip", TestFiles.Zip(("../../etc/\u0007kotu.xml", TestFiles.Ubl()))));
        Assert.Equal("indirme.zip / kotu.xml", item.Name);
    }

    [Fact]
    public void BuyukBozukVeBosDosyaHataylaDoner()
    {
        var batch = new InvoiceBatch();
        var big = new byte[DocumentFile.MaxXmlBytes + 1];
        var items = Expand(batch, "a.zip", TestFiles.Zip(("buyuk.xml", big), ("bos.xml", [])));
        Assert.Equal(["XML en çok 2 MB olabilir.", "Dosya boş."], items.Select(i => i.Error));
        Assert.All(items, i => Assert.Null(i.Data));

        // Bildirilen boyut küçük olsa da okunan fazlası alınmaz (düz XML akışı).
        Assert.Equal("XML en çok 2 MB olabilir.", Assert.Single(Expand(batch, "buyuk.xml", big)).Error);

        var broken = Assert.Single(Expand(batch, "bozuk.zip", "PK\u0003\u0004bozuk"u8.ToArray()));
        Assert.Equal(("bozuk.zip", "Zip dosyası bozuk ya da okunamıyor."), (broken.Name, broken.Error));
    }

    [Fact]
    public void FaturaSiniriTumYuklemedeOrtaktir()
    {
        var batch = new InvoiceBatch();
        var xml = TestFiles.Ubl();
        var zip = TestFiles.Zip([.. Enumerable.Range(0, InvoiceBatch.MaxInvoices - 1).Select(i => ($"{i}.xml", xml))]);

        Assert.Equal(InvoiceBatch.MaxInvoices - 1, Expand(batch, "a.zip", zip).Count);
        Assert.Single(Expand(batch, "son.xml", xml));
        Assert.False(batch.Truncated);
        Assert.Empty(Expand(batch, "fazla.xml", xml));
        Assert.True(batch.Truncated);
        Assert.Empty(Expand(batch, "b.zip", TestFiles.Zip(("x.xml", xml))));
    }

    [Fact]
    public void CokGirdiliZipAcilmaz()
    {
        var batch = new InvoiceBatch();
        var zip = TestFiles.Zip([.. Enumerable.Range(0, InvoiceBatch.MaxArchiveEntries + 1).Select(i => ($"{i}.txt", Array.Empty<byte>()))]);
        var item = Assert.Single(Expand(batch, "cok.zip", zip));
        Assert.StartsWith("Zip'te 2.000'den çok dosya var", item.Error, StringComparison.Ordinal);
    }

    [Fact]
    public void GirdiSayisiBildirilenSayiyaGuvenmedenSayilir()
    {
        // Dizin sonu kaydı 1 girdi bildirir, merkez dizinde 2.001 kayıt var: ZipArchive açılmadan reddedilir.
        var zip = TestFiles.Zip([.. Enumerable.Range(0, InvoiceBatch.MaxArchiveEntries + 1).Select(i => ($"{i}.txt", Array.Empty<byte>()))]);
        var end = zip.AsSpan().LastIndexOf("PK\u0005\u0006"u8);
        zip[end + 8] = 1;
        zip[end + 9] = 0;
        zip[end + 10] = 1;
        zip[end + 11] = 0;

        var item = Assert.Single(Expand(new InvoiceBatch(), "yalan.zip", zip));
        Assert.StartsWith("Zip'te 2.000'den çok dosya var", item.Error, StringComparison.Ordinal);
        Assert.Equal(InvoiceBatch.MaxArchiveEntries + 1, InvoiceBatch.CountEntries(new MemoryStream(zip), InvoiceBatch.MaxArchiveEntries));
    }

    [Fact]
    public void Zip64DizinSonuOkunur()
    {
        // Zip64 kaydı olan küçük arşiv (bazı araçlar her zaman yazar): girdiler yine sayılır ve açılır.
        var plain = TestFiles.Zip(("a.xml", TestFiles.Ubl()), ("b.txt", [1]));
        var end = plain.AsSpan().LastIndexOf("PK\u0005\u0006"u8);
        var start = BitConverter.ToUInt32(plain, end + 16);
        var size = BitConverter.ToUInt32(plain, end + 12);
        using var o = new MemoryStream();
        o.Write(plain, 0, end);
        var record = o.Position;
        var w = new BinaryWriter(o);
        w.Write(0x06064b50u); w.Write(44UL); w.Write((ushort)45); w.Write((ushort)45); w.Write(0u); w.Write(0u);
        w.Write(2UL); w.Write(2UL); w.Write((ulong)size); w.Write((ulong)start);
        w.Write(0x07064b50u); w.Write(0u); w.Write((ulong)record); w.Write(1u);
        w.Write(0x06054b50u); w.Write((ushort)0); w.Write((ushort)0); w.Write(ushort.MaxValue); w.Write(ushort.MaxValue);
        w.Write(uint.MaxValue); w.Write(uint.MaxValue); w.Write((ushort)0);
        w.Flush();
        var zip64 = o.ToArray();

        Assert.Equal(2, InvoiceBatch.CountEntries(new MemoryStream(zip64), InvoiceBatch.MaxArchiveEntries));
        var batch = new InvoiceBatch();
        var item = Assert.Single(Expand(batch, "z64.zip", zip64));
        Assert.Null(item.Error);
        Assert.Equal(1, batch.Skipped);
    }

    [Fact]
    public void SifreliYaDaDesteklenmeyenGirdiHataylaDoner()
    {
        // Girdinin sıkıştırma yöntemini desteklenmeyen bir değere (99, AES) çevir: yerel ve merkez başlıkta.
        var zip = TestFiles.Zip(("a.xml", TestFiles.Ubl()));
        Patch(zip, [0x50, 0x4B, 0x03, 0x04], 8);
        Patch(zip, [0x50, 0x4B, 0x01, 0x02], 10);

        var item = Assert.Single(Expand(new InvoiceBatch(), "sifreli.zip", zip));
        Assert.Equal("Zip içindeki dosya açılamadı (şifreli ya da bozuk).", item.Error);

        static void Patch(byte[] data, byte[] signature, int offset)
        {
            var at = data.AsSpan().IndexOf(signature);
            data[at + offset] = 99;
            data[at + offset + 1] = 0;
        }
    }

    [Fact]
    public void ZipBombasiToplamSinirlaDurur()
    {
        // 2 MB'lık sıfır dolu XML'ler küçük zip'e sığar; açılan toplam 256 MB'ı geçince yükleme kesilir.
        var batch = new InvoiceBatch();
        var zeros = new byte[DocumentFile.MaxXmlBytes];
        var count = (int)(InvoiceBatch.MaxExpandedBytes / zeros.Length) + 2;
        using var o = new MemoryStream();
        using (var zip = new ZipArchive(o, ZipArchiveMode.Create, leaveOpen: true))
        {
            for (var i = 0; i < count; i++)
            {
                using var s = zip.CreateEntry($"{i}.xml", CompressionLevel.SmallestSize).Open();
                s.Write(zeros);
            }
        }
        Assert.True(o.Length < 2 * 1024 * 1024);

        var items = Expand(batch, "bomba.zip", o.ToArray());
        Assert.True(batch.Truncated);
        Assert.Equal("Dosyalar açıldığında toplam boyut sınırı aşıldı; kalanlar yüklenmedi.", items[^1].Error);
        Assert.True(items.Count < count);
    }
}
