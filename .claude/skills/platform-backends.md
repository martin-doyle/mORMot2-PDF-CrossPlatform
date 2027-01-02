# Platform Backends — IFontFace / IFontProvider / IFontEnumerator (+ optional IFontShaper / IFontSubsetter)

Contracts: `src/lib/mormot.lib.core.pas` of mORMot2 (during the refactoring
the commit of `landrix/mORMot2` pinned in `docs/REFACTORING.md`)
Windows backend: mORMot2 `src/lib/mormot.lib.uniscribe.pas` (the GDI services,
the Uniscribe shaper, the FontSub subsetter)
Unix/macOS backends: mORMot2 `src/lib/mormot.lib.freetype.pas` and
`mormot.lib.harfbuzz.pas` (shaper and subsetter), at the same commit

The names of v0.10.0 (`TPdfLogFont`, `IPdfPlatformFont`, `IPdfTextShaper`,
`IPdfFontSubsetter`, `TPdfPlatformDC`...) have no alias any more; there is no
device context in the contracts.

---

## The Font Interfaces

Every platform goes through them, for every font call of the engine, without
a device context. `TPdfFontTrueType` asks `FontProvider.CreateFace` for an
`IFontFace` and reads metrics, widths, tables, the embedded face and glyph
advances by index from it; the WinAnsi and the Unicode instance share that
one face (reference counted - no destructor deletes a font). `TPdfFaceMetrics`
(`TPdfFontMeasurer`) holds a face as well. Shaping and subsetting go through
`FontShaper` and `FontSubsetter` with the face's native `Handle`.

What stays Windows-only in `mormot.pdf`:
- the `TLogFontW` overloads (`TPdfCanvas.SetFont(HDC, TLogFontW)`,
  `TPdfFontTrueType.Create(..., TLogFontW, ...)`,
  `GetRegisteredTrueTypeFont(TLogFontW)`). `SetFont(HDC, ...)` reduces the
  LOGFONT to name, style and charset and never uses its DC; the constructor
  takes its face from `GdiCreateFace(TLogFontW)` of `mormot.lib.uniscribe`,
  from the whole LOGFONT, because `lfWidth` or the precisions change widths
  and font selection, which `TFontRequest` does not carry (`TestLogFontWidth`)
- `ScreenLogPixels`: 96 in the engine on every platform; `TPdfDocumentVcl`
  and `TPdfDocumentGdi` set `GdiScreenLogPixels` (`GetDeviceCaps(LOGPIXELSY)`
  of a compatible DC) on Windows - no font service. It follows the process's
  DPI awareness: a program whose `.res` carries the Lazarus DPI-aware
  manifest gets the real DPI (144 at 150 % scaling). `TGDIPages.ExportPdfStream`
  sets its document to 96: the text baseline the bridge adds in pixels and
  the pen widths would move with the DPI (`TestExportIndependentOfScreenDpi`,
  a DPI-aware thread); a `TPdfDocumentVcl` of the program's own keeps the
  screen's
- `TPdfDocument.EmfDC` (`USE_METAFILE`), a compatible DC made when first
  needed - it stays in the engine, protected; the EMF renderer that uses it
  (`TMetaFileCanvas`, `EnumEnhMetaFile`, `TPdfEnum`'s own fonts,
  `GetTextExtentPoint32W`, which selects the face's HFONT for that one
  measure) is in `mormot.pdf.canvas`, with the printer helpers and the
  `TBitmap`/`TGraphic` conversion (GDI+ JPEG)
- the `TScriptVisAttr` filter of `AddGlyphs`/`AddGlyphsOf` (`USE_UNISCRIBE`);
  the code page helpers (`LCIDToCodePage`, `CharNextA`), which are no font
  matter

### IFontFace — One Face, Its Own State

```pascal
IFontFace = interface
  // The native handle for IFontShaper and IFontSubsetter: a HFONT on
  // Windows, a PFreeTypeFont with FreeType - valid while the face lives
  function  Handle: TFontHandle;
  function  GetTextMetrics(out Metrics: TFontMetrics): boolean;
  // ascent, descent, em-square, font box...
  function  GetOutlineMetrics(out Metrics: TFontOutlineMetrics): boolean;
  // ABC advance widths for FirstChar..LastChar - WinAnsi (cp1252) BYTE
  // values, not Unicode code points: the engine calls (32, 255) and indexes
  // the result by WinAnsi byte. Bytes 128..159 are printable punctuation in
  // WinAnsi but unassigned C1 controls in Unicode, so a backend doing a
  // Unicode lookup must translate first (FreeType: WinAnsiConvert.AnsiToWide;
  // without it the bullet #$95 and the em dash #$97 got the .notdef advance)
  function  GetCharAbcWidths(FirstChar, LastChar: cardinal;
                             out Widths: TFontCharAbcArray): boolean;
  // The advance of one glyph by glyph index, in the units of GetCharAbcWidths
  // (both backends: the hmtx advance, FontHmtxAdvance, scaled once) - for
  // a shaped glyph no character maps to
  function  GetGlyphAdvance(Glyph: cardinal; out Advance: integer): boolean;
  // Raw TrueType/OpenType table bytes (tag = 4-byte table name read as a
  // little-endian cardinal, e.g. 'cmap'; 0 = the whole font); returns bytes
  // read, or FONT_DATA_ERROR ($FFFFFFFF, GDI_ERROR on Windows)
  function  GetFontData(TableTag, Offset: cardinal;
                        Buffer: pointer; BufferSize: cardinal): cardinal;
  // The face as one standalone font file: a face of a .ttc is extracted
  // (GDI: TtcFaceIndex + ExtractSfntFromTtc; FreeType: the loaded face);
  // false if it cannot be found or extracted
  function  GetFaceFile(out Face: RawByteString): boolean;
end;
```

Metrics and widths are those of a 1000 units per em face: the engine asks
for `Height = -1000`; GDI scales to the requested height, the FreeType face
always to 1000 units. A face belongs to the thread that uses it: the GDI
face's DC is made by the thread which first measures it and is valid while
that thread lives, and all FreeType faces share one `FT_Library`: creating
and releasing a face (`FT_New_Face`, `FT_New_Memory_Face`, `FT_Done_Face`)
run under one lock of the unit (`FaceLock`) - the font directory scans of
the provider's and the enumerator's constructors run before any face and
take none, nor do the other calls on a face. `TestFacesOnThreads` is a
smoke test only: it passes without the lock too, the backend ignores the
result of `FT_Done_Face`. The FreeType unit unloads
the library only once the last face is released. The GDI face
(`TGdiFontFace`) owns its HFONT and a compatible DC made when first needed,
with the font selected into it for the face's lifetime; its destructor
restores the DC's old font, then deletes DC and font. The FreeType face
(`TFreeTypeFontFace`) owns its `PFreeTypeFont` record (`TFreeTypeFont`,
public) - `mormot.lib.harfbuzz` reads the `FT_Face` from `Handle`.

`GetFontData(0, ...)` stays raw on Windows: it returns the face's table
directory with offsets into the collection, which `TtcFaceIndex` and the
FontSub subsetter need - only `GetFaceFile` promises a font file. The
FreeType face returns the extracted face of a `.ttc` there. The two `.ttc`
helpers, `ExtractSfntFromTtc` and `TtcFaceIndex`, live in `mormot.lib.core`,
shared by both backends.

A font the backend cannot resolve (FreeType: not even DejaVu Sans or Roboto
found) gives no face; the engine then uses `TPdfNoFace`, whose queries all
fail - the metrics stay zero.

### IFontProvider — Faces

```pascal
IFontProvider = interface
  // The face the system resolves Request to; nil on failure
  function CreateFace(const Request: TFontRequest): IFontFace;
end;
```

### IFontEnumerator — Font Enumeration

```pascal
IFontEnumerator = interface
  // Add the UTF-8 family names of the TrueType fonts to List
  // (GDI: EnumFontFamiliesExW on a compatible DC of its own)
  procedure EnumTrueTypeFonts(var List: TRawUtf8DynArray);
end;
```

**`IFontNameResolver`** (optional, asked with `Supports(FontEnumerator, ...)`;
GDI only, FreeType does not implement it): `ListedFontName(Name)` gives the
name a font is listed with, for a name in another language - Windows lists one
name per font, in its own language, so a Chinese Windows has no 'Microsoft
YaHei' in the list. `CharSetFontName(CharSet)` gives the font for a Chinese,
Japanese, Korean or Thai charset: the one GDI selects for a request without a
face name, if its signature (`fsCsb`) states that code page alone among the
Asian ones, else the first font that does. GDI's choice alone is not enough:
through linked fonts it also lists fonts without any such character, and on a
German Windows 11 selects Ebrima for Korean and Big5; 'Malgun Gothic Semilight'
states the code pages of Chinese, Japanese and Korean and lacks U+4E2D. Both are used by
`TPdfDocument.GetTrueTypeFontIndex` and the default fallback font
(`TestFontNameOtherLanguage`, `TestFallbackOfCharset`).

### IFontShaper — Text Shaping (optional: Uniscribe on Windows, HarfBuzz on Linux/macOS)

```pascal
IFontShaper = interface
  // false: draw the whole text unshaped, e.g. no part needs shaping.
  // RightToLeft forces the direction, false lets the script decide
  function Shape(Text: PWideChar; Len: integer; Font: TFontHandle;
    RightToLeft: boolean; out Runs: TFontShapedRuns): boolean;
end;
```

The result is a list of parts in visual order (`TFontShapedRun`) which covers
every code unit of the text once, a part left out included: `Kind` - how to
draw it (`fskPlain` - unshaped; `fskShaped` - glyphs hold the result;
`fskSkip` - nothing), `Outcome` - why (`fsoUnknown`; `fsoDone`;
`fsoNotNeeded`; `fsoFailed`, e.g. Uniscribe's dropped item is `fskSkip` +
`fsoFailed`; `fsoMissingGlyphs`: shaped, but with the font's missing glyph
for a character it lacks). The zero values are the safe ones: a shaper sets
both fields on every run, and a run left zeroed reads as `fskPlain` +
`fsoUnknown`, which a caller draws unshaped whatever its `Kind` (as
HarfBuzz's `HB_DIRECTION_INVALID` = 0, proto3's `UNSPECIFIED`). Then
`TextStart`/`TextLen` in UTF-16 code units of the whole text, then `Glyphs`
and the parallel `Advances`, `Offsets` (to the right), `YOffsets` (upwards;
1/1000 em, empty = none; offsets never move the pen) and `Clusters`;
`Analysis` (the shaper's own: Uniscribe's packed `SCRIPT_ANALYSIS`,
HarfBuzz's `hb_script_t`) and `Rtl`, for `IFontRunShaper`.

**`IFontRunShaper`** (optional, own GUID; both shapers):
`ShapeRun(Text, Len, Font, var Run)` shapes one run of a `Shape` result
again with another face, its `Analysis` and `Rtl`, the whole text as context
(HarfBuzz) - new arrays, so a copy of the run keeps the old ones; false and
`Run` unchanged on any failure (`fsoFailed`). The engine uses it for the
fallback face (below).

The two shapers:
- **`TUniscribeShaper`** (`mormot.lib.uniscribe`): itemizes exactly `Len`
  code units (`ScriptItemize`, after `ScriptApplyDigitSubstitution`;
  `RightToLeft` sets `uBidiLevel := 1`), returns false when no item is
  complex or right-to-left, and gives one run per item in visual order
  (`ScriptLayout`); an empty item gives none. Never itemize the `#0` after
  the text: on a line of `rtl_demo` with digits it changed the bidi levels
  and the item boundaries (`0628` at level 2 and ` BA ` with it, `0628 ` at
  level 0 and `BA ` without; measured 2026-10-09, `docs/REFACTORING.md`). `ScriptShape` runs without a DC first, then with
  its own DC holding the font on `E_PENDING`/`USP_E_SCRIPT_NOT_IN_FONT`.
  Failures: `E_OUTOFMEMORY` or a failed retry -> `fskPlain` + `fsoFailed`,
  any other error -> `fskSkip` + `fsoFailed`; no glyph at all -> `fskSkip` +
  `fsoDone`. Zero-width glyphs which are no diacritic are left out (a run may
  end up with no glyph: the caller still switches to the Unicode font). No
  `Advances`/`Offsets`: the font's apply. Its `SCRIPT_CACHE` is freed per call.
  `ScriptShape` returns S_OK with the font's default glyph for a character it
  lacks - the caller has to scan for it (Microsoft): `wgDefault` comes from
  `ScriptGetFontProperties` once per call, and a kept glyph equal to it makes
  the run `fsoMissingGlyphs`. Every item, a Latin one in a complex line
  included, is shaped (`UspShapeItem`, shared with `ShapeRun`)
- **`THarfBuzzShaper`** (`mormot.lib.harfbuzz`): returns false unless
  `RightToLeft` or `NeedsShaping` (a character of Hebrew, Arabic to Myanmar
  U+0590-109F, Khmer/Mongolian, U+A800-ABFF, presentation forms - what
  Uniscribe marks complex). Otherwise one run per script run
  (`hb_unicode_script`; Common, Inherited and Unknown take the script before
  them, leading ones the first after them, as ICU's ScriptRun), each shaped
  with the whole text as context (`buffer_add_utf16` with offset and length),
  its direction from its script (`hb_script_get_horizontal_direction`,
  INVALID as LTR), the script set; every glyph, `Advances`, `Offsets`,
  `YOffsets`, `Clusters` (absolute). Glyph 0 makes a run `fsoMissingGlyphs`;
  a run HarfBuzz gives nothing for is `fskPlain` + `fsoFailed`. The face is
  sized to 1000 units per em first (`FreeTypeSetEmSize1000`), because
  `hb_ft_font_create` copies the scale of the `FT_Face` - unsized, every
  advance is 0. Visual order by bidi levels (UAX #9 L2), the base RTL with
  `RightToLeft`, LTR otherwise (as Uniscribe's `uBidiLevel`): an RTL run 1,
  an LTR run 0 on an LTR base and 2 on an RTL one; a number in RTL text is
  an LTR run of its own at level 2 (UAX #9 I2), its script that of the text
  around it (`HbNumbers`): Arabic numbers (AN) are U+0660-0669 with
  U+066B/066C, and European digits (U+0030-0039, U+06F0-06F9) after an
  Arabic, Syriac, Thaana or Hanifi Rohingya letter (W2); the others are
  European (EN). A single `. , : /` or no-break space joins two numbers of
  one class, `+ -` two European ones only (W4); `%`, currency and degree
  signs next to a European number join it (W5); a mark after a number (a
  keycap, a variation selector) stays with it. No full bidi (no FriBidi):
  no explicit embeddings, and a number before the first letter takes the
  direction of that letter's script, not the base direction (it can land on
  the wrong side of the word). `TestShaperRtlDigits` checks a number alone,
  Arabic numbers apart and with U+066B, digits in Arabic text on both bases
  and after an Arabic letter, `1.5%` in Hebrew and a keycap; Uniscribe
  passes the same cases

**The one caller**, `TPdfWrite.AddUnicodeHexTextShaped`: checks every run
before writing anything - `TextStart`/`TextLen` inside the text, at least one
code unit each, covering it exactly; a shaped run's `Advances` (if any) and
`Offsets` (if any, and only with `Advances`: this writer positions with them)
as long as its glyphs - else the whole text takes the simple path. Then
`MoveToNextLine` once, and per run: `fskPlain` or `fsoUnknown` -> the simple
path on a `#0`-terminated copy of its text; `fskShaped` -> `AddShapedRun` in
the Unicode font of the font the text was shaped with, never the font active
on the page, which an unshaped run before may have left at the fallback font
(`TestShapedAfterFallback`); a `Tj` with the font's advances, or the `TJ`
positioning when the run has `Advances`; `fskSkip` -> nothing. **Fallback**
(`AddShapedFallback`, with `UseFontFallBack`): a run with
`fsoMissingGlyphs`, or `fskPlain` + `fsoFailed` (Uniscribe: a script the
font lacks), is shaped again with the fallback face through `IFontRunShaper`
and drawn from it when that gives `fsoDone`; otherwise the simple path falls
back per character, and a missing-glyph run is drawn as it is - or raises
`EPdfInvalidOperation` under PDF/A or PDF/UA (ISO 19005-2 6.2.11.8, ISO
14289-1 7.21.8). **`YOffsets` are
not drawn yet:** `TJ` moves horizontally only; placing marks vertically
needs a text rise (`Ts`) per glyph, and Uniscribe `ScriptPlace` first
(ROADMAP "Shaped Text: Real `/ToUnicode` and Vertical Offsets").

---

## Registration

Each backend registers its implementations from its `initialization`
section, through its register routine:

```pascal
// In mormot.lib.uniscribe.pas (Windows), RegisterUniscribe:
  RegisterFontPlatform(
    TGdiFontProvider.Create,
    TGdiFontEnumerator.Create);
  OnRegisterFontData := GdiInstallFontData;       // RegisterFontData for GDI
  {$ifndef NO_USE_UNISCRIBE}
  RegisteredShaper := TUniscribeShaper.Create;   // always
  FontShaper := RegisteredShaper;
  if HasCreateFontPackage then
  begin
    RegisteredSubsetter := TFontSubSubsetter.Create;
    FontSubsetter := RegisteredSubsetter;
  end;
  {$endif NO_USE_UNISCRIBE}
// its finalization releases its own shaper and subsetter, the installed
// fonts, then FontSub.dll

// In mormot.lib.freetype.pas (Unix/macOS):
initialization
  if LoadFreeType then
    RegisterFreeType;   // RegisterFontPlatform(TFreeTypeFontProvider,
                        //   TFreeTypeFontEnumerator)
// its finalization releases them again; the library is unloaded once the
// last face is released

// In mormot.lib.harfbuzz.pas (Unix/macOS), RegisterHarfBuzz:
  if LoadHarfBuzz then
  begin
    RegisteredShaper := THarfBuzzShaper.Create;
    FontShaper := RegisteredShaper;
  end;
  if LoadHarfBuzzSubset then
  begin
    RegisteredSubsetter := THarfBuzzSubsetter.Create;
    FontSubsetter := RegisteredSubsetter;
  end;
// the Registered* unit variables let the finalization release only what
// the unit registered itself
```

`RegisterFontPlatform` of `mormot.lib.core` sets the globals `FontProvider`
and `FontEnumerator` (a nil parameter leaves the current one);
`mormot.lib.uniscribe` and `mormot.lib.harfbuzz` assign `FontShaper` and
`FontSubsetter` themselves. Each unit releases at finalization only what it
registered itself. The core calls the globals directly. Keep them variables:
the tests save, swap and restore `FontShaper` and `FontSubsetter`, and the
Android host calls `LoadFreeType` itself.

```pascal
// Check whether a platform backend has been registered:
if not FontPlatformRegistered then
  raise ESynException.Create('No PDF platform registered');
```

**Who pulls the units in — `mormot.pdf`, never the application.** Its
interface `uses` takes `mormot.lib.uniscribe` on Windows (always: it holds
the GDI services; `NO_USE_UNISCRIBE`, set for the whole project, leaves its
shaper and subsetter unregistered, so no shaping and the whole faces
embedded) and `mormot.lib.freetype` and `mormot.lib.harfbuzz` elsewhere.
`mormot.lib.harfbuzz` loads `libharfbuzz` for the shaper and
`libharfbuzz-subset` (with its own handle on `libharfbuzz`) for the
subsetter, each through `TSynLibrary`, and registers each one only when its
library resolves, so a missing library leaves shaping or subsetting off — no
build dependency. A program that names a platform unit itself (the tests use
`mormot.lib.freetype` for FreeType face checks) does no harm; no program
needs to. The POSIX units compile to empty units on Windows, as the mORMot2
package builds every unit on every target.

**One shaping switch, `UseUniscribe`, on every platform**
(`TPdfWrite.AddUnicodeHexText` -> `AddUnicodeHexTextShaped` -> `FontShaper`):
- Windows: Uniscribe itemizes the run; once one item needs shaping or
  layout, `TUniscribeShaper.Shape` shapes every item, Latin included; a
  run with none goes to the simple font
- Linux/macOS: HarfBuzz shapes a run when `RightToLeftText` is set or
  `NeedsShaping` (in the shaper) finds a character of a script that needs
  it; Latin text keeps the simple font, as with Uniscribe - a CFF face has
  none: all its text is glyphs of the Type0 font (fonts.md "CFF Faces: Type0
  Only")
- `RightToLeftText` is the direction only: the base direction of the line,
  on both platforms; each run takes its own from its script. Glyphs come back
  in visual order. Code that sets only `RightToLeftText` draws unshaped on
  every platform; `TestShapingSwitch` guards it
- Limit on Linux/macOS (no full bidi algorithm): neutral characters join
  the script run before them; numbers in RTL text are kept left to right
  (above)

---

### Registered Fonts — a Face From Bytes

```pascal
family := RegisterFontData(StringFromFile('MyFont.ttf'));   // '' if no font
family := RegisterFontData(TtcBytes, {FaceIndex=}2);       // a face of a .ttc
UnregisterFontData;                                          // forget them all
```

`mormot.lib.core` keeps the bytes and reads the family (name ID 1, Windows
Unicode English first) and the style (OS/2 `usWeightClass` >= 600, `fsSelection`
bit 0; else `head.macStyle`) itself, with `mormot.core.base` only. Register
before a document exists: `TPdfDocument` reads the enumerator's list once
(`SetFont` checks it before asking the provider).
- **FreeType:** `CreateFace` asks `FindRegisteredFont` first and opens the face
  with `FT_New_Memory_Face` at its face index; `TFreeTypeFont.Data` keeps the
  bytes alive while FreeType reads them, and `GetFontData(0)` extracts the
  face of a registered `.ttc` from them. The enumerator adds
  `AddRegisteredFontNames`
- **GDI:** `RegisterFontData` calls `OnRegisterFontData`, which
  `mormot.lib.uniscribe` sets: `AddFontMemResourceEx` installs the font for
  the process (the whole file, a collection too), so every
  `CreateFontIndirectW` finds it by name - `GdiCreateFace` from a LOGFONT as
  well; removed at finalization. Such a font is not enumerated by
  `EnumFontFamiliesExW`: the enumerator adds the registered names. A
  registered family with the name of an installed one is left to GDI's
  mapper - give test fonts names of their own. `UnregisterFontData` leaves
  the font installed for GDI - a document created before still draws with
  it; a new one no longer lists the family, so its `SetFont` falls back -
  while FreeType forgets it. **Ask with `DEFAULT_CHARSET` (1)** for a font
  without Latin: with `ANSI_CHARSET` (0, the request's default) GDI's mapper
  takes an installed font that has the code page over the registered one
  that lacks it - `mORMot Test Arabic`, whose OS/2 code pages are Arabic
  only, is not found otherwise (`TestRegisteredArabic`; `SetFont(.., 1)`
  likewise)
- **When:** after the unit initializations - `RegisterUniscribe` sets the
  hook, a font registered before it is never installed for GDI - and
  before the document; for a document that exists already,
  `TPdfDocument.AddTrueTypeFont(family)` adds the name to its list
- **Precedence:** FreeType opens a registered family before the system
  fonts; on Windows GDI's mapper chooses between a registered and an
  installed font of the same name. A test provider in front of the backend
  (`TFakeProvider`, `test_pdf_cff`) answers its own names first
- **Not here:** no decorator in the `FontProvider` global (it would outlive
  FreeType at finalization) and no `IFontProvider` method (decided for the
  test fonts, `docs/REFACTORING.md`)

The test fonts in `tests/fonts` (renamed OFL subsets, `README.md` there) are
registered this way; `TestFontFile` finds the folder from the executable.
Each has a test of its own on every platform: `TestRegisteredFont` (Latin
`glyf`), `TestRegisteredArabic` (the joined forms reached through GSUB only,
their `/W` from `hmtx`; skipped without a shaper) and `RegisteredFaceCids`
(`test_pdf_cff`: a CID-keyed CFF face whose glyph indexes are not its CIDs -
the case `SystemFaceCids` covers with Hiragino Sans GB on macOS only). Their
glyph IDs, CIDs and advances in the tests are read from the files with
fontTools, so a rebuilt font must give the same bytes (`make_test_fonts.py`
keeps the source's `head` dates). `TestTestFontFiles` registers every file,
the symbol font (one (3,0) cmap) and both faces of `mORMotTestCollection.ttc`
included. Every font test takes its face from `TestFace(TEST_SANS)` and its
siblings, or calls `EnsureTestFonts` before the document it draws with
(`test_pdf_crossplatform`): registered once, again after a test called
`UnregisterFontData`; never a second time while registered, which would
install a second copy in GDI. An installed face is an extra: a test that
needs one asks `SystemFaceExtra(self, Name)` first - one assertion either
way; a missing face of `REQUIRED_SYSTEM_FACES` (the typical faces of this
OS: on Windows Microsoft YaHei, Tahoma, MS Gothic, Nirmala UI and every other
face a Windows test asks for - Verdana, Gabriola, the UI faces of the CJK
collections, Times New Roman, Arial, Courier New; Hiragino Sans GB, Geeza
Pro, Helvetica; Droid Sans Fallback, Noto Naskh Arabic, Noto Sans CJK JP) is
reported on the console, and fails with `test_runner --require-fonts`; the
face of another OS is skipped silently - so a face a test of this OS needs
belongs in its list. The golden cases `cjk_system` and
`arabic_system` draw the golden texts in those faces, `cjk_glyf_subset` in
`mORMot Test CJK Glyf` - TrueType outlines, so FontSub subsets it on
Windows, where the CFF of Test CJK is embedded whole.

**Symbol faces.** A face whose only cmap is (3,0) (Wingdings; of the test
fonts all symbol ones but `mORMot Test Symbol Uni`) gets no charmap from
FreeType, and `FT_Load_Char` then reads a code as a glyph index. `CreateFace` selects `FT_ENCODING_MS_SYMBOL` for
it (`TFreeTypeFont.IsSymbol`). A symbol face with a Unicode platform cmap
beside its (3,0) one gets that one selected; `mORMot Test Symbol Uni`,
whose (0,3) cmap holds U+F020-F07E only, was measured `.notdef` for its
bytes (`TestRegisteredSymbol`). So `CreateFace` looks in
`FT_FaceRec.charmaps` for the (3,0) cmap the engine's `TPdfTtf.LoadCmap`
takes its glyphs from - the last one, of format 4, no (3,1) beside it
(`TFreeTypeFont.SymbolMap`) - and `GetCharAbcWidths` selects it for its
lookups only: the shaper (`hb_ft_font_create`) keeps the charmap FreeType
chose. `GetCharAbcWidths` looks a byte up at U+00xx, then U+F0xx, F1xx
and F2xx (`FT_Get_Char_Index`) - the ranges ISO
32000-1 9.6.6.4 lets a PDF viewer look in. On Windows the GDI backend
reads a symbol font's bytes with `GetGlyphIndicesA` and looks a byte it
finds no glyph for up again at U+00xx through `GetGlyphIndicesW` (a cmap
at 00xx: `mORMot Test Symbol Low`) - where its WinAnsi character is the byte, so not the
27 remapped codes of 128..159, which the engine and the subset look up as
WinAnsi (U+20AC for 128) - and
the test checks all three variants on every platform. The engine's own lookup (`FindOrAddUsedWideChar`)
tries the code, then U+F000, F100 and F200 + the WinAnsi byte
(`WideCharToWinAnsi`, the byte the simple path writes); a character with no
WinAnsi byte keeps glyph 0 and goes to the fallback font. It matters once a
symbol font has its Unicode instance - a character out of WinAnsi made it:
from then on its WinAnsi text is drawn by glyph, and a range the lookup
missed would give glyph 0, so the fallback font would draw the text
(`mORMot Test Symbol F2`, `TestSymbolFontGlyphs`). The byte comes from
`WideCharToWinAnsi`, never from the document's code page conversion
(`Engine.UnicodeBufferToAnsi`): that is the system code page, UTF-8 on POSIX
(up to three bytes for one character) and machine-dependent ('?' on Windows
for a character out of cp1252, which would draw the symbol font's '?').

## Data Types (mormot.lib.core)

### TFontRequest — Font Request Descriptor

```pascal
TFontRequest = record
  FaceName:       SynUnicode;  // font family name (e.g. 'Calibri')
  Height:         integer;     // character height in logical units (negative = em height)
  Weight:         integer;     // FW_NORMAL=400, FW_BOLD=700
  Italic:         byte;        // 0 = upright, 1 = italic
  CharSet:        byte;        // 0 = ANSI_CHARSET
  PitchAndFamily: byte;        // FF_SWISS, FF_ROMAN, etc.
end;
```

### TFontHandle

```pascal
TFontHandle = type pointer;  // IFontFace.Handle: HFONT, PFreeTypeFont
```

### TFontMetrics

```pascal
TFontMetrics = record
  tmHeight, tmAscent, tmDescent: integer;
  tmInternalLeading, tmExternalLeading: integer;
  tmAveCharWidth, tmMaxCharWidth: integer;
  tmWeight: integer;
  tmOverhang: integer;
  tmFirstChar, tmLastChar, tmDefaultChar, tmBreakChar: WideChar;
  tmItalic, tmCharSet, tmPitchAndFamily: byte;
end;
```

### TFontOutlineMetrics

```pascal
TFontOutlineMetrics = record
  otmSize:         cardinal;
  otmAscent:       integer;
  otmDescent:      integer;
  otmLineGap:      integer;
  otmItalicAngle:  integer;  // tenths of a degree; /ItalicAngle = value / 10
  otmrcFontBox:    record Left, Top, Right, Bottom: integer; end;
  otmMacAscent, otmMacDescent: integer;
  otmMacLineGap:   cardinal;
  otmEMSquare:     cardinal;
  otmCapEmHeight, otmXHeight: integer;
  otmStrikeoutPosition: integer;
  otmStrikeoutSize: cardinal;
  otmUnderscorePosition: integer;
  otmUnderscoreSize: cardinal;
end;
```

### TFontCharAbc

```pascal
TFontCharAbc = record
  abcA: integer;   // pre-character spacing (can be negative)
  abcB: cardinal;  // glyph width (always positive)
  abcC: integer;   // post-character spacing (can be negative)
end;
TFontCharAbcArray = array of TFontCharAbc;
```

Total character advance = `abcA + abcB + abcC`, and that sum is what reaches
`/Widths` in the PDF.

**The sum must equal the scaled advance exactly.** A backend scaling design
units to the 1000-per-em grid rounds each of the three members, and three
roundings accumulate to ±1.5 — enough to break ISO 14289-1 7.21.5, which allows
a deviation of 1 against the embedded font program. Scale the advance once and
give `abcB` the remainder after the two bearings; the bearings stay correct
individually, which is what the other callers of the triple need. Both faces
do this; when the bearings exceed the advance they give `abcA = abcC = 0`.

### TFontHmtx — The Advances of the Embedded Program

```pascal
TFontDataReader = function(TableTag, Offset: cardinal; Buffer: pointer;
  BufferSize: cardinal): cardinal of object;   // IFontFace.GetFontData
TFontHmtx = record Hmtx: RawByteString; LongMetrics, GlyphCount, UnitsPerEm: integer; end;
function FontHmtxLoad(const Reader: TFontDataReader; out Metrics: TFontHmtx): boolean;
function FontHmtxAdvance(const Metrics: TFontHmtx; Glyph: cardinal; Em: integer): integer;
```

`/Widths` and `/W` have to state the `hmtx` of the embedded program (PDF/A
6.2.11.5, PDF/UA 7.21.5). Neither library's own advance is that: GDI hints
at the size of the font and adds a synthesized bold, FreeType's `horiAdvance`
takes the advance of a component marked `USE_MY_METRICS` (#109). Both faces
read `head`, `hhea`, `maxp` and `hmtx` once through their own `GetFontData`
(`FontHmtxLoad`: only the bytes needed, the counts checked, a short table
refused) and take `FontHmtxAdvance` - rounded once to `Em` per em (GDI: the
font's pixels, FreeType: 1000); a glyph the face does not have is `.notdef`,
the glyphs after the last long metric share its advance. Without the tables
they keep the library's values. The engine reads `hmtx` itself for `/W`
(`TPdfTtf`, `GlyphHmtxWidth`) and rounds the same way (`HmtxToPdfWidth`), so
`/Widths` and `/W` agree.

---

## Windows Backend (mormot.lib.uniscribe)

GDI API mapping:

| Interface method | Windows API |
|---|---|
| `CreateFace` | `CreateFontIndirectW` with `OUT_TT_ONLY_PRECIS` (the face: `TGdiFontFace`; from a whole LOGFONT: `GdiCreateFace`) |
| face destructor | `SelectObject` back, `DeleteDC`, `DeleteObject` |
| (face DC) | `CreateCompatibleDC(0)` + `SelectObject`, when first needed |
| `GetTextMetrics` | `GetTextMetricsW` |
| `GetOutlineMetrics` | `GetOutlineTextMetricsW`; `otmItalicAngle` in tenths of a degree (Times New Roman Italic: -164, `TestItalicAngleDegrees`) |
| `GetCharAbcWidths` | `GetCharABCWidthsA` for the bearings (ANSI — maps the byte through the charset of the selected font, so with `ANSI_CHARSET` bytes 128..159 resolve to their WinAnsi characters; code points above 255 are not reachable through this call); the advance is the `hmtx` of the glyph (`FontHmtxAdvance`, `mormot.lib.core`): the WinAnsi character through `GetGlyphIndicesW`, a symbol face (the charset GDI selected, `GetTextCharset`) the byte through `GetGlyphIndicesA`, a byte it leaves unmapped at U+00xx through `GetGlyphIndicesW` (where its WinAnsi character is the byte) - one result per byte, or GDI's values; unmapped: glyph 0 - scaled once to the size of the font, the bearings of the same glyphs through `GetCharABCWidthsI`. GDI's own widths are hinted at that size (Verdana i: 272 at -1000, hmtx 274) and include a synthesized bold, while the regular program is embedded (#109, PDF/A 6.2.11.5); GDI's values when the tables are missing, the font has a cell height or a width, a code above 255 is asked for, or not every byte maps to one glyph; if only `GetCharABCWidthsI` fails, the advance is still `hmtx` and the bearings stay those of `GetCharABCWidthsA` |
| `GetFontData` | `GetFontData` |
| `GetGlyphAdvance` | `hmtx` of the glyph, scaled once, as `GetCharAbcWidths` (`GetCharABCWidthsI` checks the glyph, and gives the value without the tables) |
| `GetFaceFile` | `GetFontData` (`'ttcf'`, the table directory) + `TtcFaceIndex` + `ExtractSfntFromTtc` |
| `EnumTrueTypeFonts` | `EnumFontFamiliesExW` (`DEFAULT_CHARSET`, TrueType and device fonts, no `@` vertical names) on a DC of its own, plus `AddRegisteredFontNames` |
| `GdiScreenLogPixels` (no interface) | `GetDeviceCaps(CreateCompatibleDC(0), LOGPIXELSY)` |

**Variable fonts.** A named instance GDI lists as a family of its own (`Bahnschrift Condensed`) is measured as the default instance: `GetFontData` gives the whole variable file (with `fvar`), its `hmtx` the default advances, not those GDI reports for the instance (its `A` narrower in GDI than measured; `TestVariableInstanceIsDefault`, ROADMAP "Named Instances of Variable Fonts").

No additional runtime dependency — GDI is part of Windows.

---

## Unix/macOS Backend (mormot.lib.freetype)

FreeType2 API mapping:

| Interface method | FreeType2 API |
|---|---|
| `CreateFace` | a registered font: `FT_New_Memory_Face` at its face index; a file: `FT_New_Face`, face 0 of the file (the face: `TFreeTypeFontFace`) |
| face destructor | `FT_Done_Face` |
| `GetTextMetrics` | `FT_FaceRec.ascender/descender/height`, scaled to 1000 rounded half away from zero |
| `GetOutlineMetrics` | `FT_FaceRec.bbox` + scaled values, rounded half away from zero (`TestScaledNegativeMetrics`: the negative descent and FontBBox bottom of two test fonts, FontBBox left of one); `otmItalicAngle` from `post.italicAngle` (16.16), in tenths as GDI (`TestFreeTypeItalicAngle`) |
| `GetCharAbcWidths` | `WinAnsiConvert.AnsiToWide[]`, then `FT_Get_Char_Index` (the code itself without a charmap, as `FT_Load_Char`) + `FT_Load_Glyph` (`FT_LOAD_NO_SCALE`) for the bearings (`horiBearingX`/`width`); a symbol face: `FT_Get_Char_Index` at U+00xx, F0xx, F1xx, F2xx. The advance is the glyph's `hmtx` (`FontHmtxAdvance`): `horiAdvance` takes that of a component marked `USE_MY_METRICS` (Verdana's glyph 380: 1296, its hmtx 1291); `horiAdvance` only without the tables; a glyph `FT_Load_Glyph` refuses keeps its `hmtx` advance, bearings 0 (`TestBrokenGlyphAdvance`) |
| `GetFontData` | `FT_Load_Sfnt_Table` (tag byte-swapped); tag 0 of a `.ttc`: the face extracted (`ExtractSfntFromTtc`) |
| `GetGlyphAdvance` | the glyph's `hmtx` (`FontHmtxAdvance`), false past the glyph count - an outline `FT_Load_Glyph` refuses keeps it; without the tables `FT_Load_Glyph` (`FT_LOAD_NO_SCALE`) and its `horiAdvance` |
| `GetFaceFile` | `GetFontData(0)`: the loaded face; fails on a collection it could not extract |
| `EnumTrueTypeFonts` | filesystem scan + `FT_New_Face`, plus `AddRegisteredFontNames` |

**Font search paths:**

Linux (and Android):
- `/usr/share/fonts/**`
- `/usr/local/share/fonts/**`
- `~/.fonts/**`
- `~/.local/share/fonts/**`
- `/system/fonts/**` (Android)

macOS:
- `/Library/Fonts/**`
- `/System/Library/Fonts/**`
- `~/Library/Fonts/**`

If a font is not found: the provider falls back to DejaVu Sans, then Roboto
(Android), on every POSIX target; with neither it gives no face. Before
that, `TPdfCanvas.SetFont` maps a name the enumerator does not list to the
document's fallback font, Arial, DejaVu Sans, Liberation Sans or the first
listed family.

**Runtime library:** `libfreetype.so.6` (Linux) / `libfreetype.6.dylib` (macOS) — loaded at run time through `TSynLibrary` (`LoadFreeType`, Homebrew paths tried on macOS). If not present, nothing is registered and `TPdfDocument.Create` raises.

---

## Optional: IFontSubsetter (hb-subset on Linux/macOS, FontSub on Windows)

```pascal
TFontSubsetRequest = record
  Unicodes: TIntegerDynArray;  // code points whose cmap entries must survive
  Glyphs: TIntegerDynArray;    // glyph IDs that must survive
end;

IFontSubsetter = interface
  // false: face cannot be subset (invalid, library error) -> caller embeds
  // Face unchanged; glyph IDs of Output equal those of Face. Font is the
  // handle Face was read from - hb-subset ignores it (the engine hands it a
  // face already extracted from a .ttc), FontSub needs it
  function Subset(const Face: RawByteString; const Request: TFontSubsetRequest;
    Font: TFontHandle; out Output: RawByteString): boolean;
  // true if a symbol font (glyphs through a (3,0) cmap at U+F0xx) is kept;
  // false (hb-subset): PrepareFontSubsets embeds such a font whole
  function SupportsSymbolic: boolean;
end;

var FontSubsetter: IFontSubsetter;  // mormot.lib.core; nil = no subsetter
```

- `mormot.pdf` uses `mormot.lib.harfbuzz` on POSIX itself, like the FreeType
  backend: no project-side `uses` needed. Its `initialization` calls
  `LoadHarfBuzzSubset` and registers only when every symbol resolved, so
  `FontSubsetter <> nil` means "usable"
- Two libraries: `hb_subset_*` from `libharfbuzz-subset.so.0` /
  `libharfbuzz-subset.0.dylib`, `hb_blob_*`/`hb_face_*`/`hb_set_*` from
  `libharfbuzz.so.0` / `libharfbuzz.0.dylib` (Homebrew paths tried on macOS)
- Needs HarfBuzz 2.9+ (`hb_subset_or_fail`, `hb_subset_input_set_flags`); older
  libraries leave it unregistered → whole-face embedding
- Takes `glyf` (`00 01 00 00`, `true`) and CFF (`OTTO`) faces;
  `hb_face_create(blob, 0)`: no face index, the face is already extracted
- **HarfBuzz < 10.0 does not fail on a face without glyphs**: `hb_subset_or_fail`
  returns a 12-byte sfnt with no tables instead of nil. Fixed upstream in
  10.0.0 ("Subsetting will now fail if source font has no glyphs"). `Subset`
  therefore treats `numTables = 0` as failure itself — never trust a non-nil
  result alone. `TestSubsetAcceptsCff` (`'OTTO'` + 60 zero bytes) guards it;
  it only bites on such a HarfBuzz (issue #4, Ubuntu 24.04)
- HarfBuzz has no long-term releases. What the distributions ship
  (Repology):

  | Distribution | HarfBuzz | Subsetting |
  |---|---|---|
  | RHEL / AlmaLinux / Rocky 8 | 1.7.5 | off (< 2.9) |
  | Debian 11, Ubuntu 22.04 LTS, RHEL / AlmaLinux / Rocky 9 | 2.7.4 | off (< 2.9) |
  | Debian 12 | 6.0.0 | on, empty result caught (< 10.0) |
  | Ubuntu 24.04 LTS, openSUSE Leap 15.6 | 8.3.0 | on, empty result caught (< 10.0) |
  | RHEL 10 (CentOS Stream 10) | 8.4.0 | on, empty result caught (< 10.0) |
  | Debian 13, Ubuntu 25.04 / 25.10 | 10.2.0 | on |
  | Ubuntu 26.04 LTS | 12.3.2 | on |
  | Fedora 43 / 44 | 11.5.1 / 14.1.0 | on |
  | macOS (Homebrew) | the current release (rolling) | on |
- Tuning globals: `HbSubsetFlags` (default `RETAIN_GIDS or NOTDEF_OUTLINE or
  NO_HINTING`; `RETAIN_GIDS` is always forced), `HbSubsetDropLayoutTables`
  (default true: drop `GSUB/GPOS/GDEF`). No test toggles them: their size
  and rendering effects are not measured here. The layout tables are dropped
  because the PDF holds the shaped glyphs: the glyph set of the request
  already holds every shaped glyph that was drawn
- **Windows: `TFontSubSubsetter`** in `mormot.lib.uniscribe`,
  registered when `HasCreateFontPackage` (FontSub.dll) resolves.
  `CreateFontPackage` with a glyph keep list (`TTFCFP_FLAGS_GLYPHLIST`,
  `TTFMFP_SUBSET`: glyph IDs kept): `Request.Glyphs` plus every code point of
  `Request.Unicodes` resolved through the cmap of `Font` with
  `GetGlyphIndicesW` (`GGI_MARK_NONEXISTING_GLYPHS`; unmapped ones, code
  points outside the BMP and surrogates dropped). A face of a `.ttc`: the
  whole collection (`'ttcf'`) is subset, at the index `TtcFaceIndex` finds
  by the face's table directory in the collection header - from the bytes,
  not from a list of family names: such a list is wrong on Windows 11, where
  collections changed their order (`msgothic.ttc`: `MS UI Gothic` is face 1)
  and new faces are missing, and the wrong face of the collection would be
  subset. No single match -> false, and as `GetFaceFile` needs the same
  match, saving raises `EPdfInvalidOperation` (embedding required, neither a
  subset nor the whole face). `ReduceTtf` keeps the tables a PDF needs and,
  from eight on, rebuilds the directory and `head.checkSumAdjustment` - all
  words summed big-endian.
  `SupportsSymbolic` = true: GDI maps the WinAnsi bytes of a symbol font.
  Without `Font` it returns false, and for a CFF face too
  (`CreateFontPackage` takes TrueType outlines only, error 1035): such a face
  is embedded whole on Windows. Registering it loads FontSub.dll at program
  start
- How the engine builds the request and shares the result: `fonts.md` §3

---

## Document-Independent Measurement — TPdfFontMeasurer

`mormot.pdf.pas` exposes the metrics of a face **without a `TPdfDocument`**, so `TGDIPages` can lay out its pages with the widths the PDF will really use, before any document exists:

```pascal
var M: TPdfFontMeasurer;
M := TPdfFontMeasurer.Create;
try
  if M.SetFont('Helvetica', {bold=}false, {italic=}false, {standardFonts=}true) then
    W := M.TextWidth('Hello', 11);   // PDF points
finally
  M.Free;
end;
```

- `SetFont` repeats `TPdfCanvas.SetFont`'s resolution order: the base-14 AFM tables (`STANDARDFONTS`) when `aStandardFonts` is set and the name is Helvetica/Times/Courier or an alias, otherwise `FontProvider.CreateFace` on a `Height = -1000` request plus `GetCharAbcWidths(32, 255)` — i.e. 1000-per-em units, like every other width in the engine.
- Returns `false` when nothing resolves (no backend registered); the caller then falls back to its own measurement.
- Faces are cached per (name, bold, italic, standard-flag) on the measurer instance; `TPdfFaceMetrics` holds its `IFontFace` until the measurer is freed.
- Code points above WinAnsi: the face's cmap (`TPdfTtf.CreateCmap`, read on the first such code point) gives the glyph, `GetGlyphAdvance` its `hmtx` advance - the `/W` width `TextOutW` draws; a symbol face's (3,0) cmap too (`TextOutW` looks up U+F0xx there); `DefaultWidth` (the space, `/DW`) for a code point the face lacks; a base-14 font the width of `?`, which `TextOutW` writes for it; a code point above U+FFFF twice `DefaultWidth` or twice `?`, since `TextOutW` draws each UTF-16 code unit on its own (R-32). The request is `DEFAULT_CHARSET`, as the bridge (`Font.Charset` unless set) and `TGDIPages` draw: `ANSI_CHARSET` made GDI resolve another face for a face of `SYMBOL_CHARSET` only (Wingdings, `mORMot Test Symbol`); GDI resolves no face of a format 12 cmap only (`mORMot Test Format12`) either way. U+00A0 is still measured by its own glyph, though the simple-font writer draws a space: the writer has no single rule for it (a `Type0Only` face, a symbol face, the fallback font and the neighbouring characters each draw the U+00A0 glyph), so a fix must mirror each path.

---

## Compiler Switches and `{$ifdef FPC}`

Every unit starts with `{$I mormot.defines.inc}` after `interface` (by name, no relative path).

- **Enum size does not reach the C libraries.** `mormot.defines.inc` sets `{$MINENUMSIZE 1}` and `{$PACKSET 1}`, but the bindings in `mormot.lib.freetype` and `mormot.lib.harfbuzz` declare every C enum as `integer` and hold no set. Keep it that way in new bindings.
- **The `{$ifdef FPC}` branches that remain are real differences.** Those of `mormot.pdf` and `mormot.pdf.canvas`: LCL against VCL units, the compatibility types, the bitmap pixel access (the LCL's `RawImage` row length and pixel conversion against the VCL's palette), and three Windows API calls FPC declares differently — `EnumPrinters` (pointers), `GdiComment` (`var`), `EnumEnhMetaFile` (`RECT`). No mORMot2 function wraps them. `CreateFontIndirectW` needs no branch: `GdiCreateFace` in `mormot.lib.uniscribe` passes a local copy, a `var` that fits both declarations. The branches in `mormot.ui.core` and `mormot.ui.gdiplus` come with the mORMot2 originals; `mormot.pdf.report` has them in its `uses` only.
- **LCL against VCL units** (R-20): `mormot.pdf.canvas` and `mormot.pdf.report` take `LCLIntf`/`LCLType` under FPC and `Windows` under Delphi — `Windows` *before* `Graphics`, or its record `TBitmap` hides the class (dozens of errors on every `TBitmap.Create`).
- **`PDF_CANVASVIRTUAL`** (`mormot.pdf.canvas`, defined under FPC): the LCL's `TCanvas` drawing methods are virtual, Delphi 7's are static. The bridge declares `TextOut`, `TextExtent`, `TextWidth`, `TextHeight`, `Rectangle`, `Ellipse`, `RoundRect`, `Draw` with `override` or `reintroduce` by this switch, and has `DoMoveTo`/`DoLineTo` (LCL) or reintroduced `MoveTo`/`LineTo` (Delphi). `DoLineTo` checks `psClear` itself: `TFPCustomCanvas.LineTo` skips it then, our Delphi `LineTo` does not.
- **Delphi on Linux/Android** (R-27): the POSIX backends load their libraries through `TSynLibrary` of `mormot.core.os` — FPC's `dynlibs` does not exist there, and `TLibHandle` comes from `System` under FPC, from `mormot.core.os` under Delphi. There is no VCL there: `mormot.pdf.canvas` (the `TBitmap`/`TGraphic` image functions, EMF) is not for these targets, and `mormot.pdf`, which needs no VCL/LCL, takes `GetSysColor` and `MM_TEXT` from its fallback block on every POSIX target, FPC included. Android: `/system/fonts` is scanned, Roboto is the last fallback face; the app has to ship an NDK-built `libfreetype.so` (a glibc build does not load), and a program without a configured `TSynLog` family crashes in `TSynLog.FillInfo` on the first raised exception — configure it as `TSynTests.RunAsConsole` does.
- **Delphi 7 syntax**: every declaration of an overloaded method needs `overload` (FPC accepts it on one); no `Default(T)` — `mormot.pdf.report` has `NewCommand` (`Finalize` + `FillChar`); no typed constants with dynamic-array fields — build a `TTableLayout` in a function, zeroed first like a constant's omitted fields.

---

## Adding a New Platform

1. Create a new unit `mormot.lib.<library>.pas` in mORMot2 `src/lib`; it
   compiles to an empty unit on the other targets
2. Implement three classes:
   - `T<Library>FontFace(TInterfacedObject, IFontFace)`
   - `T<Library>FontProvider(TInterfacedObject, IFontProvider)`
   - `T<Library>FontEnumerator(TInterfacedObject, IFontEnumerator)`
3. Register in `initialization` via `RegisterFontPlatform(Provider, Enumerator)`;
   release only what the unit registered at `finalization`
4. Add the unit to the platform branch of the interface `uses` of
   `mormot.pdf` - no application names it

No other change to `mormot.pdf.pas` required.
