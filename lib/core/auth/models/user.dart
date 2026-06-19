class User {
  final String id;
  final String username;
  final String server;
  final String? displayName;
  final String? email;
  final String? avatar;
  final bool isAdmin;

  const User({
    required this.id,
    required this.username,
    required this.server,
    this.displayName,
    this.email,
    this.avatar,
    this.isAdmin = false,
  });

  User copyWith({
    String? id,
    String? username,
    String? server,
    String? displayName,
    String? email,
    String? avatar,
    bool? isAdmin,
  }) {
    return User(
      id: id ?? this.id,
      username: username ?? this.username,
      server: server ?? this.server,
      displayName: displayName ?? this.displayName,
      email: email ?? this.email,
      avatar: avatar ?? this.avatar,
      isAdmin: isAdmin ?? this.isAdmin,
    );
  }
}
