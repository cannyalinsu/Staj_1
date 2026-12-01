class Member {
  const Member({required this.id, required this.name, required this.color});

  final String id;
  final String name;

  /// Mıknatıs renginin sırası.
  final int color;
}

class Home {
  const Home({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.members,
  });

  final String id;
  final String name;
  final String inviteCode;
  final List<Member> members;
}
