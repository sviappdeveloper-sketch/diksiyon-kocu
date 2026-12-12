import 'package:material_ui/material_ui.dart';

/// A screen body that never moves as a whole: the content scrolls inside
/// the page while the main action stays fixed at the bottom.
class FixedActionLayout extends StatelessWidget {
  const FixedActionLayout({
    super.key,
    required this.children,
    required this.action,
    this.padding = const EdgeInsets.all(20),
  });

  final List<Widget> children;
  final Widget action;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        children: [
          Expanded(
            child: ListView(padding: padding, children: children),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: action,
          ),
        ],
      ),
    );
  }
}
