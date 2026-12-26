import 'package:flutter_bloc/flutter_bloc.dart';

class Activity {
  final DateTime time;
  final String text;
  Activity(this.text) : time = DateTime.now();
}

/// 仅在当前账号的会话中保留操作摘要，不持久化文件路径。
class ActivityCubit extends Cubit<List<Activity>> {
  ActivityCubit() : super(const []);
  void record(String text) {
    if (!isClosed) emit([Activity(text), ...state.take(19)]);
  }

  void clear() => emit(const []);
}
