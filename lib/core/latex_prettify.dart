/// Lightweight LaTeX → readable Unicode text conversion used by inline/display
/// math previews without pulling a heavy TeX engine.
library;

const Map<String, String> _symbols = <String, String>{
  r'\Leftrightarrow': '⇔',
  r'\Longleftrightarrow': '⟺',
  r'\longrightarrow': '⟶',
  r'\rightarrow': '→',
  r'\leftrightarrow': '↔',
  r'\Rightarrow': '⇒',
  r'\leftarrow': '←',
  r'\mapsto': '↦',
  r'\implies': '⟹',
  r'\iff': '⟺',
  r'\epsilon': 'ε',
  r'\varepsilon': 'ε',
  r'\approx': '≈',
  r'\equiv': '≡',
  r'\propto': '∝',
  r'\partial': '∂',
  r'\nabla': '∇',
  r'\forall': '∀',
  r'\exists': '∃',
  r'\nexists': '∄',
  r'\subset': '⊂',
  r'\supset': '⊃',
  r'\subseteq': '⊆',
  r'\supseteq': '⊇',
  r'\cup': '∪',
  r'\cap': '∩',
  r'\emptyset': '∅',
  r'\varnothing': '∅',
  r'\lambda': 'λ',
  r'\infty': '∞',
  r'\alpha': 'α',
  r'\beta': 'β',
  r'\gamma': 'γ',
  r'\delta': 'δ',
  r'\zeta': 'ζ',
  r'\eta': 'η',
  r'\theta': 'θ',
  r'\iota': 'ι',
  r'\kappa': 'κ',
  r'\mu': 'μ',
  r'\nu': 'ν',
  r'\xi': 'ξ',
  r'\pi': 'π',
  r'\rho': 'ρ',
  r'\sigma': 'σ',
  r'\tau': 'τ',
  r'\phi': 'φ',
  r'\varphi': 'φ',
  r'\chi': 'χ',
  r'\psi': 'ψ',
  r'\omega': 'ω',
  r'\Gamma': 'Γ',
  r'\Delta': 'Δ',
  r'\Theta': 'Θ',
  r'\Lambda': 'Λ',
  r'\Sigma': 'Σ',
  r'\Phi': 'Φ',
  r'\Psi': 'Ψ',
  r'\Omega': 'Ω',
  r'\times': '×',
  r'\notin': '∉',
  r'\prod': '∏',
  r'\cdot': '·',
  r'\sum': '∑',
  r'\int': '∫',
  r'\oiint': '∮',
  r'\div': '÷',
  r'\leq': '≤',
  r'\geq': '≥',
  r'\neq': '≠',
  r'\le': '≤',
  r'\ge': '≥',
  r'\ne': '≠',
  r'\to': '→',
  r'\in': '∈',
  r'\perp': '⊥',
  r'\parallel': '∥',
  r'\angle': '∠',
  r'\degree': '°',
  r'\circ': '∘',
  r'\therefore': '∴',
  r'\because': '∵',
  r'\ldots': '…',
  r'\dots': '…',
  r'\cdots': '⋯',
  r'\mid': '∣',
  r'\langle': '⟨',
  r'\rangle': '⟩',
  r'\lfloor': '⌊',
  r'\rfloor': '⌋',
  r'\lceil': '⌈',
  r'\rceil': '⌉',
  r'\uparrow': '↑',
  r'\downarrow': '↓',
  r'\star': '⋆',
  r'\ast': '∗',
  r'\oplus': '⊕',
  r'\otimes': '⊗',
};

const Map<String, String> _superscripts = <String, String>{
  '0': '⁰',
  '1': '¹',
  '2': '²',
  '3': '³',
  '4': '⁴',
  '5': '⁵',
  '6': '⁶',
  '7': '⁷',
  '8': '⁸',
  '9': '⁹',
  '+': '⁺',
  '-': '⁻',
  '−': '⁻',
  '=': '⁼',
  '(': '⁽',
  ')': '⁾',
  'n': 'ⁿ',
  'i': 'ⁱ',
  'x': 'ˣ',
};

const Map<String, String> _subscripts = <String, String>{
  '0': '₀',
  '1': '₁',
  '2': '₂',
  '3': '₃',
  '4': '₄',
  '5': '₅',
  '6': '₆',
  '7': '₇',
  '8': '₈',
  '9': '₉',
  '+': '₊',
  '-': '₋',
  '−': '₋',
  '=': '₌',
  '(': '₍',
  ')': '₎',
  'a': 'ₐ',
  'e': 'ₑ',
  'h': 'ₕ',
  'i': 'ᵢ',
  'j': 'ⱼ',
  'k': 'ₖ',
  'l': 'ₗ',
  'm': 'ₘ',
  'n': 'ₙ',
  'o': 'ₒ',
  'p': 'ₚ',
  'r': 'ᵣ',
  's': 'ₛ',
  't': 'ₜ',
  'u': 'ᵤ',
  'v': 'ᵥ',
  'x': 'ₓ',
};

String prettifyLatex(String raw) {
  var out = raw.trim();
  out = _replaceCommandsWithArgument(out, r'\text');
  out = _replaceCommandsWithArgument(out, r'\mathrm');
  out = _replaceCommandsWithArgument(out, r'\mathbf');
  out = _replaceCommandsWithArgument(out, r'\mathit');
  out = _replaceCommandsWithArgument(out, r'\operatorname');
  out = _replaceFractions(out);
  out = _replaceSqrt(out);
  out = out.replaceAll(r'\left', '').replaceAll(r'\right', '');
  out = out
      .replaceAll(r'\,', ' ')
      .replaceAll(r'\;', ' ')
      .replaceAll(r'\:', ' ')
      .replaceAll(r'\!', '')
      .replaceAll(r'\ ', ' ')
      .replaceAll(r'\quad', ' ')
      .replaceAll(r'\qquad', '  ');
  out = out.replaceAll(r'\{', '{').replaceAll(r'\}', '}');
  for (final entry in _symbols.entries) {
    final pattern = RegExp('${RegExp.escape(entry.key)}(?![a-zA-Z])');
    out = out.replaceAll(pattern, entry.value);
  }
  out = _replaceScripts(out);
  out = out.replaceAll(RegExp(r'[{}]'), '');
  out = out.replaceAll(RegExp(r' {2,}'), ' ').trim();
  return out;
}

String _replaceCommandsWithArgument(String input, String command) {
  final buffer = StringBuffer();
  var cursor = 0;
  while (cursor < input.length) {
    final idx = input.indexOf(command, cursor);
    if (idx == -1) {
      buffer.write(input.substring(cursor));
      break;
    }
    final after = idx + command.length;
    if (after < input.length && _isLetter(input[after])) {
      buffer.write(input.substring(cursor, after));
      cursor = after;
      continue;
    }
    var open = after;
    while (open < input.length && input[open] == ' ') {
      open++;
    }
    if (open >= input.length || input[open] != '{') {
      buffer.write(input.substring(cursor, after));
      cursor = after;
      continue;
    }
    final close = _matchingBrace(input, open);
    if (close == -1) {
      buffer.write(input.substring(cursor));
      break;
    }
    buffer.write(input.substring(cursor, idx));
    buffer.write(input.substring(open + 1, close));
    cursor = close + 1;
  }
  return buffer.toString();
}

String _replaceFractions(String input) {
  final buffer = StringBuffer();
  var cursor = 0;
  while (cursor < input.length) {
    final idx = input.indexOf(r'\frac', cursor);
    if (idx == -1) {
      buffer.write(input.substring(cursor));
      break;
    }
    var firstOpen = idx + 5;
    while (firstOpen < input.length && input[firstOpen] == ' ') {
      firstOpen++;
    }
    if (firstOpen >= input.length || input[firstOpen] != '{') {
      buffer.write(input.substring(cursor, idx + 5));
      cursor = idx + 5;
      continue;
    }
    final firstClose = _matchingBrace(input, firstOpen);
    if (firstClose == -1) {
      buffer.write(input.substring(cursor, idx + 5));
      cursor = idx + 5;
      continue;
    }
    var secondOpen = firstClose + 1;
    while (secondOpen < input.length && input[secondOpen] == ' ') {
      secondOpen++;
    }
    if (secondOpen >= input.length || input[secondOpen] != '{') {
      buffer.write(input.substring(cursor, idx + 5));
      cursor = idx + 5;
      continue;
    }
    final secondClose = _matchingBrace(input, secondOpen);
    if (secondClose == -1) {
      buffer.write(input.substring(cursor, idx + 5));
      cursor = idx + 5;
      continue;
    }
    final numerator = prettifyLatex(input.substring(firstOpen + 1, firstClose));
    final denominator = prettifyLatex(
      input.substring(secondOpen + 1, secondClose),
    );
    buffer.write(input.substring(cursor, idx));
    final simpleNum = _isSingleToken(numerator);
    final simpleDen = _isSingleToken(denominator);
    buffer.write(
      '${simpleNum ? numerator : '($numerator)'}/'
      '${simpleDen ? denominator : '($denominator)'}',
    );
    cursor = secondClose + 1;
  }
  return buffer.toString();
}

String _replaceSqrt(String input) {
  final buffer = StringBuffer();
  var cursor = 0;
  while (cursor < input.length) {
    final idx = input.indexOf(r'\sqrt', cursor);
    if (idx == -1) {
      buffer.write(input.substring(cursor));
      break;
    }
    var open = idx + 5;
    var index = '';
    if (open < input.length && input[open] == '[') {
      final closeIndex = input.indexOf(']', open);
      if (closeIndex == -1) {
        buffer.write(input.substring(cursor, idx + 5));
        cursor = idx + 5;
        continue;
      }
      index = prettifyLatex(input.substring(open + 1, closeIndex));
      open = closeIndex + 1;
    }
    if (open >= input.length || input[open] != '{') {
      buffer.write(input.substring(cursor, idx + 5));
      cursor = idx + 5;
      continue;
    }
    final close = _matchingBrace(input, open);
    if (close == -1) {
      buffer.write(input.substring(cursor, idx + 5));
      cursor = idx + 5;
      continue;
    }
    final inside = prettifyLatex(input.substring(open + 1, close));
    final prefix = index.isEmpty ? '' : _toSuperscript(index);
    buffer.write(input.substring(cursor, idx));
    buffer.write('$prefix√($inside)');
    cursor = close + 1;
  }
  return buffer.toString();
}

String _replaceScripts(String input) {
  final buffer = StringBuffer();
  var cursor = 0;
  while (cursor < input.length) {
    final ch = input[cursor];
    if ((ch == '^' || ch == '_') && cursor + 1 < input.length) {
      final isSuper = ch == '^';
      String token;
      var nextCursor = cursor + 1;
      if (input[nextCursor] == '{') {
        final close = _matchingBrace(input, nextCursor);
        if (close == -1) {
          buffer.write(ch);
          cursor++;
          continue;
        }
        token = input.substring(nextCursor + 1, close);
        nextCursor = close + 1;
      } else {
        token = input[nextCursor];
        nextCursor++;
      }
      final converted = isSuper ? _toSuperscript(token) : _toSubscript(token);
      if (converted.isNotEmpty) {
        buffer.write(converted);
      } else {
        buffer.write(isSuper ? '^($token)' : '_($token)');
      }
      cursor = nextCursor;
      continue;
    }
    buffer.write(ch);
    cursor++;
  }
  return buffer.toString();
}

String _toSuperscript(String token) {
  final map = token.length == 1 ? _superscripts : _superscripts;
  final buffer = StringBuffer();
  for (final rune in token.runes) {
    final ch = String.fromCharCode(rune);
    final mapped = map[ch] ?? _superscripts[ch];
    if (mapped == null) return '';
    buffer.write(mapped);
  }
  return buffer.toString();
}

String _toSubscript(String token) {
  final buffer = StringBuffer();
  for (final rune in token.runes) {
    final ch = String.fromCharCode(rune);
    final mapped = _subscripts[ch];
    if (mapped == null) return '';
    buffer.write(mapped);
  }
  return buffer.toString();
}

bool _isSingleToken(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return true;
  return !RegExp(r'[+\-−*/=<> ]').hasMatch(trimmed);
}

bool _isLetter(String ch) => RegExp(r'[A-Za-z]').hasMatch(ch);

int _matchingBrace(String input, int open) {
  var depth = 0;
  for (var i = open; i < input.length; i++) {
    final ch = input[i];
    if (ch == r'\' && i + 1 < input.length) {
      i++;
      continue;
    }
    if (ch == '{') {
      depth++;
    } else if (ch == '}') {
      depth--;
      if (depth == 0) return i;
    }
  }
  return -1;
}
