/// Bu sürümün tanımadığı alanlar. Yeni sürüm bir alan eklediyse, eski sürüm kaydı okuyup yeniden
/// yazdığında o alan silinmesin diye saklanır; toMap'te bilinen alanlar bunların üstüne yazılır.
Map<String, Object?> unknownFields(Map<String, Object?> m, Set<String> known) =>
    {
      for (final e in m.entries)
        if (!known.contains(e.key)) e.key: e.value,
    };
