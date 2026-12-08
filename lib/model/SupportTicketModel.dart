class SupportTicket {
  final int id;
  final String ticketCode;
  final int userId;
  final String userName;
  final String userEmail;
  final String category;
  final String priority;
  final String subject;
  final String status;
  final bool unreadByUser;
  final int messageCount;
  final String lastMessagePreview;
  final String lastMessageAt;
  final String createdAt;

  SupportTicket({
    required this.id,
    required this.ticketCode,
    required this.userId,
    required this.userName,
    required this.userEmail,
    required this.category,
    required this.priority,
    required this.subject,
    required this.status,
    required this.unreadByUser,
    required this.messageCount,
    required this.lastMessagePreview,
    required this.lastMessageAt,
    required this.createdAt,
  });

  factory SupportTicket.fromJson(Map<String, dynamic> json) {
    return SupportTicket(
      id: (json['id'] is int) ? json['id'] : int.tryParse('${json['id']}') ?? 0,
      ticketCode: (json['ticket_code'] ?? '').toString(),
      userId: (json['user_id'] is int) ? json['user_id'] : int.tryParse('${json['user_id']}') ?? 0,
      userName: (json['user_name'] ?? '').toString(),
      userEmail: (json['user_email'] ?? '').toString(),
      category: (json['category'] ?? 'general').toString(),
      priority: (json['priority'] ?? 'normal').toString(),
      subject: (json['subject'] ?? '').toString(),
      status: (json['status'] ?? 'open').toString(),
      unreadByUser: json['unread_by_user'] == true || json['unread_by_user'] == 1,
      messageCount: (json['message_count'] is int) ? json['message_count'] : int.tryParse('${json['message_count']}') ?? 0,
      lastMessagePreview: (json['last_message_preview'] ?? '').toString(),
      lastMessageAt: (json['last_message_at'] ?? json['created_at'] ?? '').toString(),
      createdAt: (json['created_at'] ?? '').toString(),
    );
  }

  SupportTicket copyWith({
    String? status,
    bool? unreadByUser,
    int? messageCount,
    String? lastMessagePreview,
    String? lastMessageAt,
  }) {
    return SupportTicket(
      id: id,
      ticketCode: ticketCode,
      userId: userId,
      userName: userName,
      userEmail: userEmail,
      category: category,
      priority: priority,
      subject: subject,
      status: status ?? this.status,
      unreadByUser: unreadByUser ?? this.unreadByUser,
      messageCount: messageCount ?? this.messageCount,
      lastMessagePreview: lastMessagePreview ?? this.lastMessagePreview,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
      createdAt: createdAt,
    );
  }
}

class SupportTicketMessage {
  final int id;
  final int ticketId;
  final String senderType; // 'user' | 'admin' | 'system'
  final String senderName;
  final String message;
  final bool isRead;
  final String createdAt;

  SupportTicketMessage({
    required this.id,
    required this.ticketId,
    required this.senderType,
    required this.senderName,
    required this.message,
    required this.isRead,
    required this.createdAt,
  });

  factory SupportTicketMessage.fromJson(Map<String, dynamic> json) {
    return SupportTicketMessage(
      id: (json['id'] is int) ? json['id'] : int.tryParse('${json['id']}') ?? 0,
      ticketId: (json['ticket_id'] is int) ? json['ticket_id'] : int.tryParse('${json['ticket_id']}') ?? 0,
      senderType: (json['sender_type'] ?? 'user').toString(),
      senderName: (json['sender_name'] ?? '').toString(),
      message: (json['message'] ?? '').toString(),
      isRead: json['is_read'] == true || json['is_read'] == 1,
      createdAt: (json['created_at'] ?? '').toString(),
    );
  }
}

class SupportTicketListResponse {
  final int unreadCount;
  final int countAll;
  final int countOpen;
  final int countAnswered;
  final int countClosed;
  final List<SupportTicket> tickets;

  SupportTicketListResponse({
    required this.unreadCount,
    required this.countAll,
    required this.countOpen,
    required this.countAnswered,
    required this.countClosed,
    required this.tickets,
  });

  factory SupportTicketListResponse.fromJson(Map<String, dynamic> json) {
    final counts = (json['counts'] is Map<String, dynamic>) ? json['counts'] as Map<String, dynamic> : <String, dynamic>{};
    final rawList = (json['tickets'] is List) ? json['tickets'] as List : <dynamic>[];
    return SupportTicketListResponse(
      unreadCount: (json['unread_count'] is int) ? json['unread_count'] : int.tryParse('${json['unread_count']}') ?? 0,
      countAll: (counts['all'] is int) ? counts['all'] : int.tryParse('${counts['all']}') ?? 0,
      countOpen: (counts['open'] is int) ? counts['open'] : int.tryParse('${counts['open']}') ?? 0,
      countAnswered: (counts['answered'] is int) ? counts['answered'] : int.tryParse('${counts['answered']}') ?? 0,
      countClosed: (counts['closed'] is int) ? counts['closed'] : int.tryParse('${counts['closed']}') ?? 0,
      tickets: rawList.whereType<Map<String, dynamic>>().map(SupportTicket.fromJson).toList(),
    );
  }
}

class SupportTicketDetailResponse {
  final SupportTicket ticket;
  final List<SupportTicketMessage> messages;

  SupportTicketDetailResponse({
    required this.ticket,
    required this.messages,
  });

  factory SupportTicketDetailResponse.fromJson(Map<String, dynamic> json) {
    final rawMsgs = (json['messages'] is List) ? json['messages'] as List : <dynamic>[];
    return SupportTicketDetailResponse(
      ticket: SupportTicket.fromJson((json['ticket'] ?? <String, dynamic>{}) as Map<String, dynamic>),
      messages: rawMsgs.whereType<Map<String, dynamic>>().map(SupportTicketMessage.fromJson).toList(),
    );
  }
}
