// Symbols by name, and overlays. `Symbols.car` is `/>`; `withOverlay(Symbols.gateway, 'I')` is an
// IGate (`I&`).

import 'symbols_data.dart';
import 'types.dart';

export 'symbols_data.dart' show Symbols;

final Map<String, String> _byText = {
  for (final e in namedSymbols.entries) '${e.value.table}${e.value.code}': e.key,
};

bool _isOverlayChar(String c) =>
    c.length == 1 &&
    ((c.codeUnitAt(0) >= 0x30 && c.codeUnitAt(0) <= 0x39) || (c.codeUnitAt(0) >= 0x41 && c.codeUnitAt(0) <= 0x5a));

/// A symbol from its two characters, table then code: `symbolOf('/>')`.
AprsSymbol symbolOf(String text) {
  if (text.length != 2) {
    throw RangeError('a symbol is two characters: the table (or overlay), then the code');
  }
  return AprsSymbol(text[0], text[1]);
}

/// A symbol's two characters, table then code.
String symbolText(AprsSymbol symbol) => '${symbol.table}${symbol.code}';

/// The overlay character on a symbol, if it has one (a table of `0`-`9` or `A`-`Z`).
String? overlayOf(AprsSymbol symbol) => _isOverlayChar(symbol.table) ? symbol.table : null;

/// A symbol without its overlay: an overlaid symbol is an alternate-table (`\`) symbol.
AprsSymbol withoutOverlay(AprsSymbol symbol) => _isOverlayChar(symbol.table) ? AprsSymbol('\\', symbol.code) : symbol;

/// Whether the symbol tables mark this alternate-table symbol as taking an overlay.
bool acceptsOverlay(AprsSymbol symbol) {
  final base = withoutOverlay(symbol);
  return base.table == '\\' && overlayCodes.contains(base.code);
}

/// An alternate-table symbol with an overlay character (`0`-`9` or `A`-`Z`):
/// `withOverlay(Symbols.gateway, 'I')` is `I&`. Throws for a primary-table symbol, an overlay
/// character that is not a digit or capital letter, or a symbol the tables do not mark as taking
/// an overlay.
AprsSymbol withOverlay(AprsSymbol symbol, String overlay) {
  if (!_isOverlayChar(overlay)) {
    throw RangeError('an overlay is one digit or capital letter');
  }
  final base = withoutOverlay(symbol);
  if (base.table != '\\') {
    throw RangeError('only alternate-table (\\) symbols take an overlay');
  }
  if (!overlayCodes.contains(base.code)) {
    throw RangeError('the symbol tables do not mark \\${base.code} as taking an overlay');
  }
  return AprsSymbol(overlay, base.code);
}

/// A symbol's name, e.g. `car`; an overlaid symbol has its alternate-table symbol's name.
String? symbolName(AprsSymbol symbol) {
  final base = withoutOverlay(symbol);
  return _byText['${base.table}${base.code}'];
}

/// What a symbol shows, from the symbol table, e.g. `Car`.
String? describeSymbol(AprsSymbol symbol) {
  final name = symbolName(symbol);
  return name == null ? null : namedSymbols[name]!.description;
}

/// Whether two symbols are the same.
bool sameSymbol(AprsSymbol a, AprsSymbol b) => a.table == b.table && a.code == b.code;
