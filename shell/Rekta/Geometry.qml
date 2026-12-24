pragma Singleton
import QtQuick

// Fixed values Rekta Design keeps as literals rather than tokens: its fixed geometry, the same in every theme and
// density (rekta.css:3–8), and the few numbers of its motion that rekta.css and rekta.js write out. Each value names
// the rule it comes from in Rekta Design at the pinned commit.
QtObject {
    // `.rk-menu-sep { border-top: 1px solid var(--rk-text-contrast-low) }` (rekta.css:1237), and the app bar's edge `box-shadow: inset 0 1px 0` (:1783)
    readonly property real hairline: 1
    // `.rk :focus-visible { outline: 2px solid var(--rk-focus); outline-offset: 2px }` (rekta.css:47)
    readonly property real focusRingWidth: 2
    readonly property real focusRingOffset: 2
    // `.rk-errors:focus-visible { outline-offset: 4px }` (rekta.css:515), `.rk-chart-svg:focus-visible` (:813): the largest offset a control gives its ring
    readonly property real focusRingOffsetFar: 4
    // `.rk-sec { --_rk-ring-reach: calc(2px + 4px) }` (rekta.css:1715): a clipping container leaves this much free at an edge
    readonly property real focusRingReach: focusRingWidth + focusRingOffsetFar
    // `.rk-tile:focus-visible { outline: 2px solid currentColor; outline-offset: -5px }` (rekta.css:177)
    readonly property real focusRingInsetOnFill: 5
    // `.rk-kicker { letter-spacing: 0.02em }` (rekta.css:74), in em of the kicker's own size
    readonly property real kickerLetterSpacing: 0.02
    // `.rk-key { line-height: 1.5 }` (rekta.css:1249)
    readonly property real keyLineHeight: 1.5
    // `.rk-clamp { line-clamp: 3 }` on the one main title (rekta.css:198)
    readonly property int titleMaxLines: 3

    // `.rk-region[aria-busy='true']::before { height: 2px }` (rekta.css:1056–1057)
    readonly property real busyLineHeight: 2
    // `.rk-progress { height: 4px; background: color-mix(in srgb, currentColor 20%, transparent) }` (rekta.css:293)
    readonly property real progressHeight: 4
    readonly property real progressTrackOpacity: 0.2
    // `.rk-meter { height: 6px }` (rekta.css:854)
    readonly property real meterHeight: 6
    // A level indicator's value: `.rk-toast-level { min-width: 4ch }` (rekta.css:1468)
    readonly property int levelValueMinChars: 4
    // `.rk-tag { gap: 6px }`, `.rk-tag::before { width: 8px; height: 8px }` (rekta.css:964–965)
    // The same square starts a field's error: `.rk-field[data-status='error'] .rk-hint::before { width: 8px; height: 8px;
    // margin-right: 6px }` (rekta.css:509), and a destructive button's word: `.rk-btn[data-status='error']::before`
    // (rekta.css:427)
    readonly property real tagGap: 6
    readonly property real tagMark: 8
    // In the ink toast: `.rk-toast:not([data-status]) .rk-tag::before { box-shadow: 0 0 0 1px currentColor }`
    // (rekta.css:1413)
    readonly property real tagEdge: 1
    // `.rk-dots > i { width: 4px; height: 4px }`, five of them (rekta.css:872–876)
    readonly property int dotCount: 5
    readonly property real dotSize: 4
    // Under reduced motion `left: calc(50% - 22px + n × 10px)` (rekta.css:1755)
    readonly property real dotRestOffset: 22
    readonly property real dotRestSpacing: 10
    // `.rk-input { padding: 0 12px; border: 1px solid … }`, in error `padding-inline: 11px; border: 2px solid …` (rekta.css:491, :507)
    readonly property real inputPadding: 12
    readonly property real inputBorder: 1
    readonly property real inputErrorBorder: 2
    // `.rk-search { max-width: 24rem }`, its icon `left: 10px; width: 16px; height: 16px`, the input's text from 32px
    // (rekta.css:1117–1119); a rem is 16 logical px
    readonly property real searchMaxWidth: 384
    readonly property real searchIconStart: 10
    readonly property real searchIconSize: 16
    readonly property real searchPaddingStart: 32
    // `select.rk-input { padding-right: 36px; background-position: right 18px center, right 14px center }`: the chevron's
    // two 4px arms meet 18px before the end of the padding box (rekta.css:536–538)
    readonly property real selectPaddingEnd: 36
    readonly property real selectChevronEnd: 18
    // A combobox (rekta.css:557–562): `.rk-combo > .rk-input { padding-right: 40px }`; its button `inset: 1px 1px 1px
    // auto; width: 36px`, the chevron's two 4px arms from 14px into it, 8 × 4px in all (forms.md:175)
    readonly property real comboPaddingEnd: 40
    readonly property real comboButton: 36
    readonly property real comboChevronStart: 14
    readonly property real comboChevronWidth: 8
    // An option of a combobox's list (rekta.css:566–567): `::before { width: 10px; height: 6px; margin: -3px 2px 0 0 }`,
    // chosen a tick, `border-width: 0 0 2px 2px; transform: rotate(-45deg)`
    readonly property real optionTickWidth: 10
    readonly property real optionTickHeight: 6
    readonly property real optionTickRaise: 3
    readonly property real optionTickGap: 2
    readonly property real optionTickStroke: 2
    readonly property real optionTickAngle: -45
    // `.rk-toggle-track { width: 46px; height: 22px; padding: 2px; border: 2px }`, the thumb `width: 12px` moving
    // `translateX(34px)`, the fill `calc(100% - 14px)` of the content box (rekta.css:577–587; border-box, :42)
    readonly property real toggleWidth: 46
    readonly property real toggleHeight: 22
    readonly property real togglePadding: 2
    readonly property real toggleBorder: 2
    readonly property real toggleThumb: 12
    // `.rk-toggle-word { min-width: 2.2em }` (rekta.css:594), in em of the word's size
    readonly property real toggleWordWidth: 2.2
    // `.rk-range` track `height: 6px`, thumb `width: 10px; height: 24px` (rekta.css:625, :629); `.rk-range + output
    // { min-width: 3.5em }` (:640), in em of the value's size
    readonly property real sliderTrack: 6
    readonly property real sliderThumbWidth: 10
    readonly property real sliderThumbHeight: 24
    readonly property real sliderOutputWidth: 3.5
    // `.rk-segments > label { border: 2px solid … }`, joined by `margin-left: -2px` (rekta.css:654, :657)
    readonly property real segmentBorder: 2
    // `.rk-btn { border: 2px solid transparent }` (rekta.css:414); more contrast colours it (:1781)
    readonly property real buttonBorder: 2
    // `.rk-btn[data-rk-pending]::after { inset: auto 0 -6px }` (rekta.css:1083): the line runs under the button and ends
    // 6px below its padding box
    readonly property real pendingLineBelow: 6
    // `.rk-btn--icon > svg { width: 20px; height: 20px }` (rekta.css:448)
    readonly property real buttonGlyph: 20
    // `.rk-tile { padding: 12px }` (rekta.css:161); a preview tile's foot, `.rk-tile-foot { padding: var(--rk-space-s) 12px }`
    // (rekta.css:213)
    readonly property real tilePadding: 12
    // `.rk-tile-word { top: 10px; right: 12px }` (rekta.css:178)
    readonly property real tileWordTop: 10
    readonly property real tileWordRight: 12
    // Under more contrast `.rk-tile[data-status] { box-shadow: inset 0 0 0 2px var(--_rk-mark) }` (rekta.css:1780)
    readonly property real tileStatusFrame: 2
    // A press gives up once the pointer moves this far: `> (start.touch ? 8 : 4)` (rekta.js:365)
    readonly property real pressSlopMouse: 4
    readonly property real pressSlopTouch: 8
    // `.rk-stat b { line-height: 1 }` (rekta.css:179)
    readonly property real statLineHeight: 1
    // `.rk-launch-count { line-height: 1 }` (rekta.css:261)
    readonly property real launchCountLineHeight: 1
    // `.rk-launch-peek { line-clamp: 2 }` (rekta.css:263)
    readonly property int launchLineCount: 2
    // `.rk-tile-msg { line-clamp: 4 }`, `.rk-w2 > .rk-tile-msg { line-clamp: 6 }` (rekta.css:200, :203)
    readonly property int tileMessageLines: 4
    readonly property int tileMessageLinesWide: 6
    // `.rk-actions > .rk-why { flex: 1 1 12rem }` (rekta.css:522); the web build writes 16px as 1rem
    readonly property real whyBasis: 192
    // `.rk-float { min-width: 12rem; max-width: min(24rem, …); max-height: min(24rem, 60dvh); border: 1px solid … }`
    // (rekta.css:1195–1196); a rem is 16 logical px, as the web build writes lengths (scripts/build.mjs:91)
    readonly property real floatMinWidth: 192
    readonly property real floatMaxSize: 384
    readonly property real floatMaxHeightShare: 0.6
    readonly property real floatBorder: 1
    // `.rk-palette { width: min(40rem, calc(100% - 2 * var(--rk-space-m))); max-height: min(28rem, 70dvh) }`
    // (rekta.css:1240)
    readonly property real paletteWidth: 640
    readonly property real paletteMaxHeight: 448
    readonly property real paletteMaxHeightShare: 0.7
    // `@keyframes rk-float-in { from { opacity: 0; transform: translateY(var(--_rk-from, -4px)) } }`, 4px from below
    // when above its control (rekta.css:1204; the tip :693–694).
    readonly property real floatShift: 4
    // `.rk-menu-item:focus-visible { outline-offset: -2px }` (rekta.css:1211), the active row of a long list's
    // (rekta.css:774) and the grip's (rekta.css:759)
    readonly property real focusRingInsetInRow: 2
    // A long list's row: `padding: 0 var(--rk-space-s) 0 calc(14px + var(--rk-space-s))` (rekta.css:770); chosen, a
    // checkmark in that padding: `left: var(--rk-space-xs); top: 50%; width: 10px; height: 6px; margin-top: -5px;
    // border-left: 2px …; border-bottom: 2px …; transform: rotate(-45deg)` (rekta.css:775–777)
    readonly property real listRowLead: 14
    readonly property real listCheckWidth: 10
    readonly property real listCheckHeight: 6
    readonly property real listCheckRaise: 5
    readonly property real listCheckStroke: 2
    readonly property real listCheckAngle: -45
    // Beyond the rows in view, `over = 6` more either side exist (rekta.js:4318)
    readonly property int listRowsAround: 6
    // `.rk-ghost { width: 8em; height: 0.75em }` (rekta.css:1075), in em of the text size
    readonly property real ghostWidth: 8
    readonly property real ghostHeight: 0.75
    // `.rk-menu-item[role='menuitemcheckbox']::before { width: 10px; height: 10px; border: 1px solid currentColor }`
    // (rekta.css:1213)
    readonly property real menuCheck: 10
    readonly property real menuCheckBorder: 1
    // `.rk-menu-item[aria-haspopup='menu']::after, .rk-menu-back::before { width: 6px; height: 6px; border-width: 1.6px 1.6px 0 0 }`
    // (rekta.css:1229–1230); the chevron back is turned -135° and set 2px to the trailing side: `.rk-menu-back::before
    // { transform: translateX(2px) rotate(-135deg) }` (rekta.css:1234); the chevron on, at the end of an item with a
    // level, is turned 45° and set 2px to the leading side: `.rk-menu-item[aria-haspopup='menu']::after
    // { transform: translateX(-2px) rotate(45deg) }` (rekta.css:1232)
    readonly property real chevronSize: 6
    readonly property real chevronStroke: 1.6
    readonly property real chevronBackTurn: -135
    readonly property real chevronBackNudge: 2
    readonly property real chevronOnTurn: 45
    readonly property real chevronOnNudge: 2
    // `.rk-tip { max-width: min(20rem, …); padding: 4px var(--rk-space-s) }` (rekta.css:689–690)
    readonly property real tipMaxWidth: 320
    readonly property real tipPaddingY: 4
    // `.rk-ab { gap: 6px; min-width: 48px; min-height: 48px; padding: 0 10px }`, `.rk-ab svg { width: 20px; height: 20px }`
    // (rekta.css:976, :988)
    readonly property real appBarControl: 48
    readonly property real appBarControlPadding: 10
    readonly property real appBarControlGap: 6
    readonly property real appBarGlyph: 20
    // `.rk-ab-mid[data-rk-priority='pinned'] { max-width: 50% }` of the bar (rekta.css:1012)
    readonly property real appBarPinnedShare: 0.5
    // A bar with little room shows "at most three" running things, the ones used last (navigation.md, "A few running
    // things, by last use", :436).
    readonly property int appBarRecentRuns: 3
    // The glass's blur, `.rk-appbar { backdrop-filter: blur(12px) }` (rekta.css:973). KWin blurs the shell's glass at
    // its strength 5, the closest to 12px (kwin/kwinrc), which measures 32px from 10 to 90 % across a sharp edge at 1x.
    // Bjørge's dual filter measures the same in three passes down and up with each tap 2.05 half texels out;
    // rekta-fadeback blurs what lies behind a see-through window with it, as glass is.
    readonly property int glassBlurPasses: 3
    readonly property real glassBlurOffset: 2.05

    // rekta-core's month: today 2px inside its day-cell, `in = { cell.x + 2, … }` (core/src/controls.c:921).
    // ponytail: a week column one cell wide is the shell's own from before Rekta had a month to look at; 0.6.0 has no
    // week column (core/src/controls.c:896–898; rekta.css:1185–1189).
    readonly property real monthTodayInset: 2
    readonly property real monthWeekColumn: Tokens.dayCell

    // Parts of one heft, within 1/20, start in reading order half a duration-stagger apart, six steps at most:
    // `Math.round(h * 20)`, `Math.min(n, 6) * step / 2` (rekta.js:427–438)
    readonly property int sameHeftSteps: 6
    readonly property real sameHeftStagger: 0.5
    readonly property real sameHeftWithin: 0.05

    // Tiles building in, tiles with news at once and the parts of a place rising follow one another four steps at most, the
    // rest with the fourth: `min(var(--rk-i, 0), 3)` (rekta.css:173–174), `Math.min(news.n, 3)` (rekta.js:5083),
    // `Math.min(order.indexOf(after[i]) + (early ? 1 : 0), 3)` (rekta.js:600)
    readonly property int greetSteps: 3
    // Coming and going in a list or a grid (rekta.js:5020–5021, :5029, :5033–5034, :5054): a tile arrives from
    // `translateY(6px) scale(0.96)`, a row from `translateY(-6px)`; a tile leaves to
    // `scale(0.9)`, a row to `translateX(12px)`; past `going.length + coming.length > 60` the change applies at once.
    readonly property real arriveShift: 6
    readonly property real arriveTileScale: 0.96
    readonly property real leaveTileScale: 0.9
    readonly property real leaveRowDrift: 12
    readonly property int presenceAtOnceAbove: 60
    // A resized box's content stays hidden to `{ opacity: 0, offset: 0.55 }` of its glide, then fades in (rekta.js:5010)
    readonly property real resizeContentFrom: 0.55
    // Ahead of Rekta, which has no rule for these yet: a window that glides to a size within
    // a third of its own keeps its last picture until the new one is there; a box waits 2 s from setting off for a slow
    // program, then glides back; a new window waits 0.8 s at most for the others to make room.
    readonly property real aheadGlideKeepsPictureWithin: 1 / 3
    readonly property int aheadGlideProgramWait: 2000
    readonly property int aheadGlideNewWindowWait: 800
    // A context menu opened by the keys stands at `r.left + Math.min(24, r.width / 2)`, `r.top + Math.min(r.height, 32)`
    // of its item; a long press gives up past `> 8`px; a scroll that moves the item `> 2`px closes the menu
    // (rekta.js:3663, :3687, :3705)
    readonly property real contextMenuAtX: 24
    readonly property real contextMenuAtY: 32
    readonly property real longPressSlop: 8
    readonly property real contextMenuScrollSlop: 2
    // A peek over d, duration-moderate: the old content leaves over `d * 0.6` (rekta.js:5142), the new one comes over
    // `d * 0.8` after `delay: d * 0.2` (rekta.js:5162)
    readonly property real peekOutShare: 0.6
    readonly property real peekInDelay: 0.2
    readonly property real peekInShare: 0.8
    // `.rk-spark polyline { stroke-width: 2; stroke-linejoin: round }` in the sparkline's 200 × 28 box (rekta.css:308,
    // :311); `[data-rk-live='stale'] .rk-spark { opacity: 0.35 }` (rekta.css:803)
    readonly property real sparkBoxWidth: 200
    readonly property real sparkBoxHeight: 28
    readonly property real sparkStroke: 2
    // `@keyframes rk-wipe { from { clip-path: inset(-2px 100% -2px -2px) } to { clip-path: inset(-2px) } }`: the uncovered
    // area starts 2px before the box and reaches 2px past it (rekta.css:313)
    readonly property real sparkWipeOverhang: 2
    readonly property real sparkStaleOpacity: 0.35

    // `.rk-icon { width: 20px; height: 20px }` (rekta.css:697)
    readonly property real iconSize: 20
    // `.rk-toast { max-width: 32rem }` sideways (rekta.css:1634)
    readonly property real toastMaxWidth: 512
    // A toast rises 12px from the app bar, compact: `.rk-toasts { --_rk-from: 12px }` (rekta.css:1623) in `@keyframes
    // rk-toast-in { from { opacity: 0; transform: translateY(var(--_rk-from)) } }` (rekta.css:1470). A level display is a
    // toast (`.rk-toast--level`, rekta.css:1464) and arrives as one (motion.md:167), so a display alone rises the same.
    readonly property real toastRise: 12
    // A notification's title and text, each: `.rk-toast-text { line-clamp: 2 }` (rekta.css:1431)
    readonly property int toastMaxLines: 2
    // The action's divider: `border-left: 1px solid color-mix(in srgb, currentColor 20%, transparent)` (rekta.css:1448)
    readonly property real toastDividerOpacity: 0.2
    // `.rk-toast-act:focus-visible { outline: 2px solid currentColor; outline-offset: -10px }` (rekta.css:1451)
    readonly property real toastFocusInset: 10
    // The undo window's line: `border-top: 2px solid` (rekta.css:1458)
    readonly property real toastLine: 2
    // `@keyframes rk-banner-in { from { opacity: 0; transform: translateY(-8px) } }` (rekta.css:1497)
    readonly property real bannerShift: 8
    // The button that says how many updates wait: `.rk-live-more { padding: 2px var(--rk-space-s) }` (rekta.css:805); it
    // arrives with `@keyframes rk-arrive { from { opacity: 0; transform: translateY(-8px) } }` (rekta.css:1337)
    readonly property real liveMorePadding: 2
    readonly property real arriveDrop: 8

    // The Start is a place called up many times an hour, so the windows step back and forward behind it at half the pace of
    // a place change, `called ? 0.5 : 1` (motion.md:147; rekta.js:615).
    readonly property real startTempo: 0.5

    // enter(): a row arrives from `translateY(-6px)` (rekta.js:5021); leave(): a row drifts to `translateX(12px)`
    // (rekta.js:5034)
    readonly property real rowEnterShift: 6
    readonly property real rowLeaveDrift: 12
    // A row dragged towards its trailing edge past half its width goes when let go (motion.md:163).
    readonly property real rowPullAway: 0.5

    // `.rk-sheet { width: min(32rem, 100%) }` (rekta.css:1267), a rem being 16 logical px
    readonly property real sheetMaxWidth: 512
    // `@keyframes rk-from-top { from { opacity: 0; transform: translateY(-16px) } }` (rekta.css:1335); a sheet leaves
    // back up the same way (rekta.js:2042)
    readonly property real sheetShift: 16

    // `.rk-grip { width: 24px }`, its six squares `center / 20px` (rekta.css:757–758)
    readonly property real gripWidth: 24
    readonly property real gripGlyph: 20
    // A grip's drag starts once the pointer has moved 4px up or down: `if (Math.abs(dy) < 4) return` (rekta.js:3967)
    readonly property real gripDragStart: 4
    // The lifted item: `outline: 1px solid var(--rk-text-contrast-medium); outline-offset: -1px` (rekta.css:761)
    readonly property real liftedEdge: 1

    // A wheel line counts 16 px (`deltaMode === 1 ? 16`, rekta.js:1121, :1250)
    readonly property real wheelLinePixels: 16

    // Scrolling has come to rest once what it shifted is gone but for this, `gap < 0.05 && Math.abs(give) < 0.05`
    // (rekta.js elastic(), :5528)
    readonly property real scrollRestShift: 0.05

    // A panorama fits with 1px to spare, `before(n) + (n - 1) * g <= edge + 1`; the window's edge is inside a section
    // within half a pixel, `… + xl <= edge + 0.5 && edge - 0.5 <= … - xl` (rekta.js spread(), :1149–1150)
    readonly property real panoramaFitSlack: 1
    readonly property real panoramaEdgeSlack: 0.5

    // The thin scrollbar's gutter, as wide as the platforms' classic thin bar reserves, with the grip inset in it
    // (docs/layout.md:52–54)
    readonly property real scrollbarGutter: 10
    readonly property real scrollbarInset: 2
}
