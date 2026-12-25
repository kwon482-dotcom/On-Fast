import 'package:flutter/widgets.dart';

/// 모달 닫힘 애니메이션이 완전히 끝난 뒤 TextEditingController 등
/// ChangeNotifier 리소스를 안전하게 해제하는 스코프 위젯
class DisposableControllerScope extends StatefulWidget {
  final List<ChangeNotifier> controllers;
  final Widget child;

  const DisposableControllerScope({
    super.key,
    required this.controllers,
    required this.child,
  });

  @override
  State<DisposableControllerScope> createState() =>
      _DisposableControllerScopeState();
}

class _DisposableControllerScopeState extends State<DisposableControllerScope> {
  @override
  void dispose() {
    for (final controller in widget.controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
