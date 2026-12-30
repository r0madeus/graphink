import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livemd_flutter/livemd_flutter.dart';
import 'package:locus/core/latex_prettify.dart';
import 'package:locus/ui/latex_math.dart';

void main() {
  group('LaTeX prettifier', () {
    test('converts symbols, fractions, sqrt and scripts', () {
      expect(prettifyLatex(r'\alpha \le \beta'), 'α ≤ β');
      expect(prettifyLatex(r'\frac{a+b}{c}'), '(a+b)/c');
      expect(prettifyLatex(r'\frac{1}{2} + x^2'), '1/2 + x²');
      expect(prettifyLatex(r'\sqrt{x^2 + y^2}'), '√(x² + y²)');
      expect(prettifyLatex(r'\sqrt[3]{x}'), '³√(x)');
      expect(prettifyLatex(r'a_{12} + \text{sabit}'), 'a₁₂ + sabit');
      expect(prettifyLatex(r'\sum_{i=1}^{n} i'), '∑ᵢ₌₁ⁿ i');
    });
  });

  group('Live Preview inline math', () {
    test('parser recognizes inline \$...\$ nodes and ignores currency', () {
      const parser = MarkdownSyntaxParser();
      final tree = parser.parse('E = \$mc^2\$ ve fiyat \$5 ile \$6');
      final math = tree.lines.first.inlines
          .where((n) => n.kind == MarkdownInlineKind.math)
          .toList();
      expect(math, hasLength(1));
      expect(math.first.contentRange.textIn(tree.source), r'mc^2');
      final currency = parser.parse('\$5 ve \$6 sonu');
      expect(
        currency.lines.first.inlines
            .where((n) => n.kind == MarkdownInlineKind.math)
            .length,
        0,
      );
    });

    testWidgets('renders math widget when caret is outside expression', (
      tester,
    ) async {
      final controller = LiveMarkdownController(
        text: r'Formül $E = mc^2$ ve $\alpha$ son',
        selection: const TextSelection.collapsed(offset: 0),
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 300,
              child: LiveMarkdownEditor(
                controller: controller,
                mathBuilder: (context, expression, style) => LatexMath(
                  expression: expression,
                  inline: true,
                  style: style,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LatexMath), findsNWidgets(2));
      expect(find.text('E = mc²'), findsOneWidget);
      expect(find.text('α'), findsOneWidget);
    });

    testWidgets('indentation guides appear for nested list lines', (
      tester,
    ) async {
      final controller = LiveMarkdownController(
        text: '- Ana\n  - Alt\n    - Derin\n  - Alt 2\n- Son',
        selection: const TextSelection.collapsed(offset: 0),
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: LiveMarkdownEditor(controller: controller),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final layer = find.byKey(const ValueKey('indent-guide-layer'));
      expect(layer, findsOneWidget);
      final positioned = find.descendant(
        of: layer,
        matching: find.byType(Positioned),
      );
      expect(positioned, findsAtLeastNWidgets(2));
    });
  });

  group('Reading view inline math', () {
    testWidgets('renders \$...\$ through custom inline syntax', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MarkdownBody(
              data: r'Formül $E = mc^2$ ve $\alpha \le \beta$.',
              inlineSyntaxes: [LatexInlineSyntax()],
              builders: <String, MarkdownElementBuilder>{
                'locus-math': LatexElementBuilder(),
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LatexMath), findsNWidgets(2));
      expect(find.text('E = mc²'), findsOneWidget);
      expect(find.text('α ≤ β'), findsOneWidget);
    });

    testWidgets('ignores math inside inline code spans', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MarkdownBody(
              data: r'Kod `$x^2$` ve $y^2$.',
              inlineSyntaxes: [LatexInlineSyntax()],
              builders: <String, MarkdownElementBuilder>{
                'locus-math': LatexElementBuilder(),
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LatexMath), findsOneWidget);
      expect(find.text('y²'), findsOneWidget);
    });

    testWidgets('does not treat currency as inline math', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MarkdownBody(
              data: r'Fiyat $5 ve $10 arası.',
              inlineSyntaxes: [LatexInlineSyntax()],
              builders: <String, MarkdownElementBuilder>{
                'locus-math': LatexElementBuilder(),
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LatexMath), findsNothing);
      expect(find.textContaining(r'$5 ve $10'), findsOneWidget);
    });
  });
}
