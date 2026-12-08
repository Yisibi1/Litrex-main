import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../model/DashboardResponse.dart';
import '../utils/Extensions/shared_pref.dart';
import '../utils/RetentionService.dart';

enum LibraryStatus { reading, completed, want_to_read }

class LibraryBook {
  final Book book;
  LibraryStatus status;
  int currentPage;
  int totalPages;
  DateTime lastReadDate;

  LibraryBook({
    required this.book,
    required this.status,
    required this.currentPage,
    required this.totalPages,
    required this.lastReadDate,
  });

  double get progress => totalPages > 0 ? currentPage / totalPages : 0.0;

  Map<String, dynamic> toJson() {
    return {
      'book': book.toJson(),
      'status': status.name,
      'currentPage': currentPage,
      'totalPages': totalPages,
      'lastReadDate': lastReadDate.toIso8601String(),
    };
  }

  factory LibraryBook.fromJson(Map<String, dynamic> json) {
    return LibraryBook(
      book: Book.fromJson(json['book']),
      status: LibraryStatus.values.firstWhere((e) => e.name == json['status'], orElse: () => LibraryStatus.reading),
      currentPage: json['currentPage'] ?? 0,
      totalPages: json['totalPages'] ?? 0,
      lastReadDate: json['lastReadDate'] != null ? DateTime.parse(json['lastReadDate']) : DateTime.now(),
    );
  }
}

class LibraryStore extends ChangeNotifier {
  List<LibraryBook> _books = [];

  List<LibraryBook> get books => _books;

  List<LibraryBook> get readingBooks => _books.where((b) => b.status == LibraryStatus.reading).toList();
  List<LibraryBook> get completedBooks => _books.where((b) => b.status == LibraryStatus.completed).toList();
  List<LibraryBook> get wantToReadBooks => _books.where((b) => b.status == LibraryStatus.want_to_read).toList();

  LibraryBook? get latestReadingBook {
    if (readingBooks.isEmpty) return null;
    return readingBooks.reduce((a, b) => a.lastReadDate.isAfter(b.lastReadDate) ? a : b);
  }

  LibraryStore() {
    _loadLibrary();
  }

  Future<void> _loadLibrary() async {
    String? jsonStr = getStringAsync('USER_LIBRARY_DATA');
    if (jsonStr.isNotEmpty) {
      try {
        List<dynamic> jsonList = jsonDecode(jsonStr);
        _books = jsonList.map((e) => LibraryBook.fromJson(e)).toList();
        notifyListeners();
      } catch (e) {
        print("Error loading library: $e");
      }
    }
  }

  Future<void> _saveLibrary() async {
    String jsonStr = jsonEncode(_books.map((e) => e.toJson()).toList());
    await setValue('USER_LIBRARY_DATA', jsonStr);
    notifyListeners();
  }

  void addBook(Book book, LibraryStatus status) {
    int index = _books.indexWhere((b) => b.book.id == book.id);
    if (index >= 0) {
      _books[index].status = status;
      _books[index].lastReadDate = DateTime.now();
    } else {
      _books.add(LibraryBook(
        book: book,
        status: status,
        currentPage: 0,
        totalPages: 0,
        lastReadDate: DateTime.now(),
      ));
    }
    _saveLibrary();
  }

  void updateProgress(Book book, int currentPage, int totalPages) {
    int index = _books.indexWhere((b) => b.book.id == book.id);
    if (index >= 0) {
      _books[index].currentPage = currentPage;
      if (totalPages > 0) _books[index].totalPages = totalPages;
      _books[index].lastReadDate = DateTime.now();

      if (currentPage >= totalPages && totalPages > 0) {
        _books[index].status = LibraryStatus.completed;
      } else {
        _books[index].status = LibraryStatus.reading;
      }
    } else {
      _books.add(LibraryBook(
        book: book,
        status: currentPage >= totalPages && totalPages > 0 ? LibraryStatus.completed : LibraryStatus.reading,
        currentPage: currentPage,
        totalPages: totalPages,
        lastReadDate: DateTime.now(),
      ));
    }
    _saveLibrary();

    // Only sync built-in catalog books (addonSource == null) with 10s debounce
    if (book.addonSource == null || book.addonSource!.isEmpty) {
      RetentionService.instance.scheduleProgressSync(book, currentPage, totalPages);
    }
  }

  /// Merge reading progress fetched from server (keeps whichever lastReadDate is newer)
  Future<void> mergeServerProgress(List<Map<String, dynamic>> serverItems) async {
    if (serverItems.isEmpty) return;
    bool changed = false;

    for (final item in serverItems) {
      final rawBook = item['book'];
      if (rawBook is! Map) continue;

      final book = Book.fromJson(Map<String, dynamic>.from(rawBook));
      if (book.id == null || book.id!.isEmpty) continue;

      final int serverPage = item['current_page'] is int
          ? item['current_page'] as int
          : int.tryParse('${item['current_page'] ?? 0}') ?? 0;
      final int serverTotal = item['total_pages'] is int
          ? item['total_pages'] as int
          : int.tryParse('${item['total_pages'] ?? 0}') ?? 0;
      final DateTime serverDate =
          DateTime.tryParse('${item['last_read_at'] ?? ''}') ?? DateTime.now();
      final LibraryStatus serverStatus =
          (item['status']?.toString() == 'completed')
              ? LibraryStatus.completed
              : LibraryStatus.reading;

      final int idx = _books.indexWhere(
        (b) => b.book.id == book.id && (b.book.addonSource == null || b.book.addonSource!.isEmpty),
      );

      if (idx >= 0) {
        if (serverDate.isAfter(_books[idx].lastReadDate)) {
          _books[idx].currentPage = serverPage;
          if (serverTotal > 0) _books[idx].totalPages = serverTotal;
          _books[idx].status = serverStatus;
          _books[idx].lastReadDate = serverDate;
          changed = true;
        }
      } else {
        _books.add(
          LibraryBook(
            book: book,
            status: serverStatus,
            currentPage: serverPage,
            totalPages: serverTotal,
            lastReadDate: serverDate,
          ),
        );
        changed = true;
      }
    }

    if (changed) {
      await _saveLibrary();
    }
  }

  void removeBook(String bookId) {
    _books.removeWhere((b) => b.book.id == bookId);
    _saveLibrary();
  }

  bool isInLibrary(String bookId) {
    return _books.any((b) => b.book.id == bookId);
  }

  LibraryStatus? getBookStatus(String bookId) {
    try {
      return _books.firstWhere((b) => b.book.id == bookId).status;
    } catch (e) {
      return null;
    }
  }
}

// Global instance
final libraryStore = LibraryStore();
