import 'package:material_ui/material_ui.dart';

import 'legal_texts.dart';

/// Privacy policy (`gizlilik`) or terms of use (`kosullar`), readable
/// without an account.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.doc});

  final String doc;

  @override
  Widget build(BuildContext context) {
    final isTerms = doc == 'kosullar';
    return Scaffold(
      appBar: AppBar(
        title: Text(isTerms ? LegalTexts.termsTitle : LegalTexts.privacyTitle),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: SelectableText(
            isTerms ? LegalTexts.terms : LegalTexts.privacy,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.5),
          ),
        ),
      ),
    );
  }
}
