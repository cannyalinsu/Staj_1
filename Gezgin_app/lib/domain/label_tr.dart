/// ML Kit temel modelinin (İngilizce) etiketlerinden gezi fotoğraflarında
/// sık çıkanların Türkçesi. Sözlükte olmayan etiket gösterilmez.
const labelTr = <String, String>{
  // Doğa
  'Sky': 'gökyüzü', 'Cloud': 'bulut', 'Sunset': 'gün batımı',
  'Sea': 'deniz', 'Beach': 'plaj', 'Lake': 'göl', 'River': 'nehir',
  'Waterfall': 'şelale', 'Mountain': 'dağ', 'Hill': 'tepe',
  'Forest': 'orman', 'Jungle': 'orman', 'Tree': 'ağaç', 'Plant': 'bitki',
  'Flower': 'çiçek', 'Garden': 'bahçe', 'Grass': 'çimen', 'Leaf': 'yaprak',
  'Rock': 'kaya', 'Cliff': 'yar', 'Cave': 'mağara', 'Desert': 'çöl',
  'Sand': 'kum', 'Snow': 'kar', 'Ice': 'buz', 'Iceberg': 'buzdağı',
  'Canyon': 'kanyon', 'Volcano': 'yanardağ', 'Lighthouse': 'deniz feneri',
  'Rainbow': 'gökkuşağı', 'Surfing': 'sörf', 'Skiing': 'kayak',
  'Swimming': 'yüzme', 'Hiking': 'yürüyüş', 'Camping': 'kamp',
  'Bonfire': 'kamp ateşi', 'Fireworks': 'havai fişek', 'Night': 'gece',
  'Pier': 'iskele', 'Marina': 'marina', 'Pool': 'havuz', 'Field': 'tarla',
  // Şehir ve yapı
  'Building': 'bina', 'Skyscraper': 'gökdelen', 'Tower': 'kule',
  'Bridge': 'köprü', 'Church': 'kilise', 'Temple': 'tapınak',
  'Mosque': 'cami', 'Castle': 'kale', 'Palace': 'saray',
  'Monument': 'anıt', 'Statue': 'heykel', 'Fountain': 'çeşme',
  'Museum': 'müze', 'Park': 'park', 'Road': 'yol', 'Street': 'sokak',
  'Infrastructure': 'altyapı', 'Factory': 'fabrika', 'Stadium': 'stadyum',
  'Shipwreck': 'batık', 'Ruins': 'kalıntı', 'Arch': 'kemer',
  'Dome': 'kubbe', 'Wall': 'duvar', 'Window': 'pencere', 'Door': 'kapı',
  'Stairs': 'merdiven', 'Roof': 'çatı', 'Market': 'pazar',
  'Shopping': 'alışveriş', 'Restaurant': 'restoran', 'Cafe': 'kafe',
  'Room': 'oda', 'Kitchen': 'mutfak', 'Bedroom': 'yatak odası',
  'Furniture': 'mobilya', 'Table': 'masa', 'Chair': 'sandalye',
  'Couch': 'kanepe', 'Shelf': 'raf', 'Lamp': 'lamba',
  'Interior design': 'iç mekân', 'Aquarium': 'akvaryum',
  // Ulaşım
  'Car': 'araba', 'Vehicle': 'taşıt', 'Bicycle': 'bisiklet',
  'Motorcycle': 'motosiklet', 'Bus': 'otobüs', 'Train': 'tren',
  'Airplane': 'uçak', 'Boat': 'tekne', 'Ship': 'gemi', 'Sailboat': 'yelkenli',
  'Canoe': 'kano', 'Wheel': 'tekerlek', 'Tractor': 'traktör',
  // Yiyecek ve içecek
  'Food': 'yemek', 'Bread': 'ekmek', 'Cake': 'pasta', 'Dessert': 'tatlı',
  'Fruit': 'meyve', 'Vegetable': 'sebze', 'Pizza': 'pizza',
  'Cheeseburger': 'hamburger', 'Hot dog': 'sosisli', 'Cookie': 'kurabiye',
  'Coffee': 'kahve', 'Tea': 'çay', 'Wine': 'şarap', 'Beer': 'bira',
  'Cocktail': 'kokteyl', 'Juice': 'meyve suyu', 'Ice cream': 'dondurma',
  'Meal': 'öğün', 'Soup': 'çorba', 'Seafood': 'deniz ürünü',
  'Bento': 'yemek kutusu', 'Cup': 'fincan', 'Tableware': 'sofra',
  // Canlılar
  'Dog': 'köpek', 'Cat': 'kedi', 'Bird': 'kuş', 'Horse': 'at',
  'Cattle': 'büyükbaş', 'Sheep': 'koyun', 'Duck': 'ördek', 'Fish': 'balık',
  'Butterfly': 'kelebek', 'Insect': 'böcek', 'Pet': 'evcil hayvan',
  'Person': 'insan', 'Crowd': 'kalabalık', 'Selfie': 'özçekim',
  'Smile': 'gülümseme', 'Team': 'grup', 'Baby': 'bebek',
  // Etkinlik ve nesne
  'Concert': 'konser', 'Musical instrument': 'çalgı', 'Musical': 'müzik',
  'Dance': 'dans', 'Party': 'parti', 'Circus': 'sirk', 'Carnival': 'karnaval',
  'Sports': 'spor', 'Running': 'koşu', 'Painting': 'resim', 'Art': 'sanat',
  'Sculpture': 'heykel', 'Flag': 'bayrak', 'Map': 'harita',
  'Umbrella': 'şemsiye', 'Bag': 'çanta', 'Shoe': 'ayakkabı',
  'Hat': 'şapka', 'Sunglasses': 'güneş gözlüğü', 'Book': 'kitap',
  'Toy': 'oyuncak', 'Balloon': 'balon', 'Tent': 'çadır', 'Flora': 'bitki',
};

/// İngilizce etiketleri çevirir; tekrarları ve bilinmeyenleri atar.
List<String> translateLabels(Iterable<String> english, {int max = 5}) {
  final out = <String>[];
  for (final e in english) {
    final tr = labelTr[e];
    if (tr != null && !out.contains(tr)) out.add(tr);
    if (out.length == max) break;
  }
  return out;
}
