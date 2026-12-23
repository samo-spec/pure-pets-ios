# RTL and localization contract

Derive supported languages and formatting from the target. Treat Arabic RTL and English LTR as first-class when required, without imposing product-specific locale choices on unrelated targets.

## Preserve language ownership

- Reuse the target's localization tables, string catalogs, wrappers, and runtime language owner.
- Preserve existing keys and translator context.
- Avoid a second global language singleton or bypass around established switching behavior.
- Avoid concatenated translated fragments and guessed plural rules.
- Use locale-aware formatting for dates, times, numbers, currency, measurements, lists, names, phone numbers, and calendars.

## Author RTL behavior

- Use logical leading and trailing layout.
- Use semantic forward and backward symbols where available.
- Mirror only directional artwork and transitions; preserve neutral, brand, media, and playback imagery unless product evidence says otherwise.
- Verify navigation, interactive dismissal, paging, focus order, charts, progress, and motion direction in both layout directions.
- Preserve Arabic hierarchy and reading order instead of mechanically reversing an English composition.

## Protect mixed-script content

- Isolate identifiers, URLs, email, phone, code, version strings, and technical keys when bidirectional ordering can become ambiguous.
- Keep copyable technical values accurate while presenting readable labels around them.
- Test Arabic and Latin names, numerals, punctuation, units, and truncation together.
- Verify VoiceOver language and pronunciation across mixed content.

## Test adaptation

Test all applicable combinations:

- Arabic RTL and English LTR;
- long and short translations;
- plural and grammatical variants;
- compact and regular widths;
- portrait, landscape, and multitasking;
- keyboard shown and hidden;
- Dynamic Type through AX5;
- missing media and validation errors;
- live language change and restored state.

Use the product contract, locale, and user preference to select digits, calendars, currency placement, fonts, and cultural conventions. Never assume a font, country, weekend, phone prefix, or currency globally.
