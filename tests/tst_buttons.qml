pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import "ContactSheets.js" as ContactSheets
import "Glide.js" as Glide

TestCase {
    id: testCase

    name: "Buttons"
    // Objects created inside an invisible test case are never rendered, so contact sheets would stay empty.
    visible: true
    when: windowShown
    width: 1000
    height: 600

    Component {
        id: buttonComponent

        Button {
            text: "save schedule"
            pendingText: "saving schedule…"
        }
    }

    Component {
        id: liveMoreComponent

        LiveMore {
            count: 2
        }
    }

    Component {
        id: statusFillComponent

        Item {
            property bool statusFill: true
        }
    }

    Component {
        id: iconComponent

        IconButton {
            icon: "close"
            label: "close"
        }
    }

    Component {
        id: spy

        SignalSpy {
            signalName: "clicked"
        }
    }

    Component {
        id: sheetComponent

        // Each kind in each state on the current theme's ground: resting, pressed, focused, pending, disabled.
        Rectangle {
            width: 980
            height: grid.height + 2 * Tokens.spaceL
            color: Tokens.color.bg

            Grid {
                id: grid

                x: Tokens.spaceL
                y: Tokens.spaceL
                columns: 5
                columnSpacing: Tokens.spaceL
                rowSpacing: Tokens.spaceXl
                verticalItemAlignment: Grid.AlignVCenter

                Repeater {
                    model: ["", "primary", "quiet", "destructive"]

                    delegate: Repeater {
                        id: kind

                        required property string modelData

                        model: ["resting", "pressed", "focused", "pending", "disabled"]

                        delegate: Button {
                            required property string modelData

                            objectName: `${kind.modelData || "framed"}-${modelData}`
                            variant: kind.modelData
                            text: kind.modelData === "destructive" ? "delete" : "save"
                            pendingText: kind.modelData === "destructive" ? "deleting…" : "saving…"
                            pending: modelData === "pending"
                            disabledReason: modelData === "disabled" ? "no changes" : ""
                        }
                    }
                }

                IconButton { icon: "close"; label: "close" }
                IconButton { icon: "more"; label: "more"; variant: "quiet" }
                IconButton { icon: "search"; label: "search"; variant: "primary" }
                Button { icon: "plus"; text: "add" }
                IconButton { icon: "close"; label: "close"; disabledReason: "busy" }
            }
        }
    }

    // The default accent is ink, the text colour, and on-accent is the ground; colour tests give both their own colour.
    property color inkLight
    property color textOnInkLight

    function initTestCase() {
        inkLight = Tokens.light.accent;
        textOnInkLight = Tokens.light.textOnAccent;
    }

    function cleanup() {
        Tokens.light.accent = inkLight;
        Tokens.light.textOnAccent = textOnInkLight;
        Prefs.motion = "system";
        Prefs.theme = "system";
        Prefs.density = "auto";
        Prefs.systemHasTouch = false;
        Prefs.contrast = "system";
    }

    function test_each_kind_takes_its_colours_from_the_tokens() {
        Prefs.theme = "light";
        Tokens.light.accent = "#1f5fd1";
        Tokens.light.textOnAccent = "#fffbe0";
        const expected = [
            ["", "transparent", "transparent", Tokens.color.textPrimary],
            ["primary", Tokens.color.accent, Tokens.color.accent, Tokens.color.textOnAccent],
            ["quiet", "transparent", "transparent", Tokens.color.textContrastHigh],
            ["destructive", "transparent", "transparent", Tokens.color.textPrimary]
        ];
        for (const [variant, fill, frame, ink] of expected) {
            const button = createTemporaryObject(buttonComponent, testCase, { variant: variant });
            compare(findChild(button, "fill").color, Qt.color(fill), `${variant} fill`);
            compare(findChild(button, "frame").border.color, Qt.color(frame), `${variant} frame`);
            compare(findChild(button, "frame").border.width, 2, `${variant} frame width`);
            compare(findChild(button, "label").color, ink, `${variant} words`);
            compare(findChild(button, "label").font.weight, Tokens.fontWeightSemibold);
            compare(findChild(button, "fill").radius, 0);
        }
    }

    function test_under_more_contrast_every_button_without_a_fill_is_framed_in_its_words_colour() {
        Prefs.contrast = "more";
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const expected = [
                ["", Tokens.color.textPrimary],
                ["quiet", Tokens.color.textContrastHigh],
                ["destructive", Tokens.color.textPrimary],
                ["primary", Tokens.color.accent]
            ];
            for (const [variant, frame] of expected) {
                const button = createTemporaryObject(buttonComponent, testCase, { variant: variant, icon: "close" });
                compare(findChild(button, "frame").border.color, frame, `${theme} ${variant} frame`);
                compare(findChild(button, "frame").border.width, 2, `${theme} ${variant} frame width`);
            }
        }
    }

    function test_a_destructive_button_keeps_its_words_in_ink_in_every_contrast() {
        for (const contrast of ["system", "more"]) {
            Prefs.contrast = contrast;
            const button = createTemporaryObject(buttonComponent, testCase, { variant: "destructive", icon: "close" });
            compare(findChild(button, "label").color, Tokens.color.textPrimary, `${contrast} words`);
            compare(findChild(button, "glyph").color, Tokens.color.textPrimary, `${contrast} glyph`);
            compare(findChild(button, "mark").color, Tokens.color.statusErrorFull, `${contrast} square`);
        }
    }

    function test_under_more_contrast_a_disabled_button_is_framed_in_disabled_grey_and_without_it_not_at_all() {
        for (const variant of ["", "primary", "quiet", "destructive"]) {
            const button = createTemporaryObject(buttonComponent, testCase, { variant: variant, icon: "close", disabledReason: "no changes" });
            compare(findChild(button, "frame").border.color.a, 0, `${variant} has no frame`);
            Prefs.contrast = "more";
            compare(findChild(button, "frame").border.color, Tokens.color.disabled, `${variant} frame under more contrast`);
            compare(findChild(button, "label").color, Tokens.color.disabled);
            compare(findChild(button, "glyph").color, Tokens.color.disabled);
            Prefs.contrast = "system";
        }
    }

    function test_a_destructive_button_puts_the_error_square_before_its_glyph_and_its_word() {
        const plain = createTemporaryObject(buttonComponent, testCase, { icon: "close" });
        const button = createTemporaryObject(buttonComponent, testCase, { variant: "destructive", icon: "close" });
        const mark = findChild(button, "mark");
        const glyph = findChild(button, "glyph");
        verify(!findChild(plain, "mark").visible, "no other kind has it");
        verify(mark.visible);
        compare(mark.width, 8);
        compare(mark.height, 8);
        compare(mark.radius, 0);
        compare(glyph.x - (mark.x + mark.width), Tokens.spaceS, "space-s before the glyph");
        verify(mark.x < findChild(button, "label").x);
        compare(findChild(button, "box").width - findChild(plain, "box").width, 8 + Tokens.spaceS, "the width grows by the square and its gap");
        compare(mark.mapToItem(findChild(button, "box"), 0, 0).y + mark.height / 2, findChild(button, "box").height / 2, "centred on the line");
    }

    function test_a_disabled_destructive_button_greys_its_square_and_a_running_one_keeps_it() {
        const button = createTemporaryObject(buttonComponent, testCase, { variant: "destructive", disabledReason: "no changes" });
        compare(findChild(button, "mark").color, Tokens.color.disabled);
        button.disabledReason = "";
        button.pending = true;
        verify(findChild(button, "mark").visible, "the square stays while it runs");
        compare(findChild(button, "mark").color, Tokens.color.statusErrorFull);
    }

    function test_the_height_follows_the_density() {
        for (const density of ["compact", "comfortable"]) {
            Prefs.density = density;
            const button = createTemporaryObject(buttonComponent, testCase);
            compare(findChild(button, "box").height, Tokens.controlHeight, density);
        }
        verify(Tokens.controlHeight === 44, "comfortable is the larger one");
    }

    function test_hover_and_press_lay_the_hover_colour_over_it() {
        const button = createTemporaryObject(buttonComponent, testCase, { variant: "primary" });
        const press = findChild(button, "press");
        compare(press.color, Tokens.color.hover);
        compare(press.opacity, 0);
        mousePress(findChild(button, "box"));
        compare(press.opacity, 1, "the primary's overlay changes at once");
        mouseRelease(findChild(button, "box"));
    }

    function test_a_click_acts_without_giving_focus() {
        const button = createTemporaryObject(buttonComponent, testCase);
        const clicks = createTemporaryObject(spy, testCase, { target: button });
        mouseClick(findChild(button, "box"));
        compare(clicks.count, 1);
        verify(!button.activeFocus, "only the keyboard brings the ring");
    }

    function test_on_a_status_fill_the_ring_is_text_primary_whatever_the_variant() {
        const fill = createTemporaryObject(statusFillComponent, testCase);
        for (const variant of ["primary", "destructive", ""]) {
            const button = createTemporaryObject(buttonComponent, fill, { variant: variant });
            button.forceActiveFocus(Qt.TabFocusReason);
            compare(findChild(button, "ring").border.color, Tokens.color.textPrimary, variant);
        }
    }

    function test_space_and_enter_act() {
        const button = createTemporaryObject(buttonComponent, testCase);
        const clicks = createTemporaryObject(spy, testCase, { target: button });
        button.forceActiveFocus();
        keyClick(Qt.Key_Space);
        keyClick(Qt.Key_Return);
        keyClick(Qt.Key_Enter);
        compare(clicks.count, 3);
    }

    readonly property easingCurve easeBase: ({ type: Easing.Bezier, bezierCurve: Tokens.easeBase })

    // Sampled frame by frame: scale over duration-press on ease-base, both ways at the same pace, where Rekta's comes back
    // over duration-short (rekta.css:372, :377).
    function sinkStray(box: var, from: real, to: real, act: var): real {
        const ticks = Glide.ticks(testCase);
        const steps = Glide.record(box, "scale");
        const since = Date.now();
        act();
        tryVerify(() => box.scale === to, 1000);
        return Glide.strayOf([{ steps, from, to }], Tokens.durationPress, easeBase, since, ticks);
    }

    function test_a_press_sinks_the_button_to_row_press_scale_and_lets_it_up_over_duration_press() {
        Prefs.motion = "on";
        const button = createTemporaryObject(buttonComponent, testCase);
        const box = findChild(button, "box");
        compare(box.scale, 1, "at rest it stands whole");
        verify(!box.layer.enabled, "without a layer, so its words stay sharp");
        const sinking = sinkStray(box, 1, Tokens.rowPressScale, () => mousePress(box));
        verify(sinking < 0.08, `it sinks along ease-base, off by ${sinking}`);
        const rising = sinkStray(box, Tokens.rowPressScale, 1, () => mouseRelease(box));
        verify(rising < 0.08, `and comes back at the same pace, off by ${rising}`);
    }

    function test_under_reduced_motion_the_sink_is_at_once() {
        Prefs.motion = "off";
        const button = createTemporaryObject(buttonComponent, testCase);
        const box = findChild(button, "box");
        mousePress(box);
        compare(box.scale, Tokens.rowPressScale);
        mouseRelease(box);
        compare(box.scale, 1);
    }

    function test_a_button_that_cannot_act_does_not_sink() {
        Prefs.motion = "off";
        const disabled = createTemporaryObject(buttonComponent, testCase, { disabledReason: "no changes" });
        const running = createTemporaryObject(buttonComponent, testCase, { pending: true });
        for (const button of [disabled, running]) {
            const box = findChild(button, "box");
            mousePress(box);
            compare(box.scale, 1, button.disabled ? "disabled" : "pending");
            mouseRelease(box);
        }
    }

    function test_the_ring_and_the_pending_line_sink_with_the_button() {
        Prefs.motion = "off";
        const button = createTemporaryObject(buttonComponent, testCase);
        const box = findChild(button, "box");
        const ring = findChild(button, "ring");
        const wide = () => ring.mapToItem(testCase, ring.width, 0).x - ring.mapToItem(testCase, 0, 0).x;
        const whole = wide();
        mousePress(box);
        compare(wide(), whole * Tokens.rowPressScale);
        mouseRelease(box);
        compare(findChild(button, "pendingLine").parent, box);
    }

    function test_the_live_more_button_is_a_quiet_one_framed_only_under_more_contrast_and_sinks_when_pressed() {
        Prefs.motion = "off";
        const more = createTemporaryObject(liveMoreComponent, testCase);
        const frame = findChild(more, "frame");
        compare(frame.border.color.a, 0, "no frame at rest");
        compare(frame.border.width, Geometry.buttonBorder);
        compare(more.scale, 1);
        mousePress(more);
        compare(more.scale, Tokens.rowPressScale);
        mouseRelease(more);
        compare(more.scale, 1);
        Prefs.contrast = "more";
        compare(frame.border.color, Tokens.color.textContrastHigh, "in its words' colour");
    }

    function test_the_live_more_button_sinks_along_ease_base_over_duration_press() {
        Prefs.motion = "on";
        const more = createTemporaryObject(liveMoreComponent, testCase);
        tryCompare(more, "entry", 1, 1000);
        for (const [from, to, act] of [[1, Tokens.rowPressScale, () => mousePress(more)], [Tokens.rowPressScale, 1, () => mouseRelease(more)]]) {
            const ticks = Glide.ticks(testCase);
            const steps = Glide.record(more, "scale");
            const since = Date.now();
            act();
            tryVerify(() => more.scale === to, 1000);
            const stray = Glide.strayOf([{ steps, from, to }], Tokens.durationPress, easeBase, since, ticks);
            verify(stray < 0.08, `it moves along ease-base from ${from} to ${to}, off by ${stray}`);
        }
    }

    function test_a_pending_button_keeps_its_width_and_refuses() {
        const button = createTemporaryObject(buttonComponent, testCase, { pendingText: "saving…" });
        const clicks = createTemporaryObject(spy, testCase, { target: button });
        const box = findChild(button, "box");
        const width = box.width;
        button.pending = true;
        compare(findChild(button, "label").text, "saving…");
        compare(box.width, width, "a shorter label keeps the width");
        compare(findChild(button, "label").color, Tokens.color.textPrimary, "it keeps its colours");
        button.forceActiveFocus();
        verify(button.activeFocus, "it stays focusable");
        keyClick(Qt.Key_Space);
        keyClick(Qt.Key_Return);
        mouseClick(box);
        compare(clicks.count, 0);
        button.pendingText = "saving the whole schedule…";
        verify(box.width > width, "a longer one may grow, as min-width does");
    }

    // rekta.js pending() shows the line after busy-delay and takes it away with the label, without busy-min.
    function test_the_pending_line_waits_for_busy_delay_and_goes_with_the_label() {
        const button = createTemporaryObject(buttonComponent, testCase);
        const line = findChild(button, "pendingLine");
        const box = findChild(button, "box");
        compare(line.y, box.height + 2, "it runs 2px under the frame");
        compare(line.width, box.width - 4);
        const shows = Glide.record(line, "visible");
        const began = Date.now();
        button.pending = true;
        verify(!line.visible, "not at once");
        tryCompare(line, "visible", true, Tokens.durationBusyDelay * 2);
        verify(shows[0].at - began >= Tokens.durationBusyDelay / 2, "not before busy-delay");
        button.pending = false;
        compare(findChild(button, "label").text, "save schedule");
        verify(!line.visible, "the line goes with the label");
    }

    function test_a_second_run_waits_busy_delay_again() {
        const button = createTemporaryObject(buttonComponent, testCase, { pending: true });
        const line = findChild(button, "pendingLine");
        tryCompare(line, "visible", true, Tokens.durationBusyDelay * 2);
        button.pending = false;
        wait(50);
        button.pending = true;
        verify(!line.visible, "no flash: busy-delay holds again");
        tryCompare(line, "visible", true, Tokens.durationBusyDelay * 2);
    }

    function test_a_slow_click_is_still_a_click() {
        const button = createTemporaryObject(buttonComponent, testCase);
        const clicks = createTemporaryObject(spy, testCase, { target: button });
        const box = findChild(button, "box");
        mousePress(box);
        // Past the time after which a pointer handler takes a press for a long one, unless told otherwise.
        const handler = createTemporaryQmlObject("import QtQuick; TapHandler {}", testCase);
        wait(handler.longPressThreshold * 1000 + 100);
        mouseRelease(box);
        compare(clicks.count, 1);
    }

    function test_pending_replaces_the_glyph_with_the_words() {
        const button = createTemporaryObject(buttonComponent, testCase, { icon: "plus", text: "add", pendingText: "add…" });
        const glyph = findChild(button, "glyph");
        const box = findChild(button, "box");
        const label = findChild(button, "label");
        const width = box.width;
        verify(glyph.visible);
        button.pending = true;
        verify(!glyph.visible);
        compare(label.text, "add…");
        compare(box.width, width, "a shorter pending label keeps the resting width");
        button.pendingText = "adding the whole schedule…";
        compare(box.width, label.implicitWidth + 2 * (Tokens.controlPadding + 2), "the glyph leaves no room behind");
        const icon = createTemporaryObject(iconComponent, testCase, { pending: true });
        verify(!findChild(icon, "glyph").visible);
        compare(findChild(icon, "label").text, "…");
        compare(findChild(icon, "box").width, Tokens.controlHeight, "the icon button stays square");
    }

    function test_the_reason_sits_on_the_line_of_the_words() {
        const button = createTemporaryObject(buttonComponent, testCase, { disabledReason: "no changes" });
        const box = findChild(button, "box");
        const why = findChild(button, "why");
        compare(why.y + why.baselineOffset, box.y + box.baselineOffset);
        const label = findChild(button, "label");
        compare(box.baselineOffset, box.mapFromItem(label, 0, label.baselineOffset).y);
    }

    function test_under_reduced_motion_the_pending_line_stands_still() {
        Prefs.motion = "off";
        const button = createTemporaryObject(buttonComponent, testCase, { pending: true });
        const line = findChild(button, "pendingLine");
        tryCompare(line, "shown", true, Tokens.durationBusyDelay * 2);
        const segment = findChild(line, "segment");
        compare(segment.x, 0);
        compare(segment.width, line.width);
        compare(findChild(line, "busySegment").ink, Tokens.color.textContrastMedium);
    }

    function test_a_disabled_button_stays_focusable_says_why_and_refuses() {
        const button = createTemporaryObject(buttonComponent, testCase, { variant: "primary", disabledReason: "no changes" });
        const clicks = createTemporaryObject(spy, testCase, { target: button });
        const why = findChild(button, "why");
        verify(why.visible);
        compare(why.text, "no changes");
        compare(button.Accessible.description, "no changes");
        compare(findChild(button, "fill").color, Qt.color("transparent"), "never filled");
        compare(findChild(button, "frame").border.color.a, 0, "no frame");
        compare(findChild(button, "label").color, Tokens.color.disabled);
        mousePress(findChild(button, "box"));
        compare(findChild(button, "press").opacity, 0, "no press colour");
        mouseRelease(findChild(button, "box"));
        button.forceActiveFocus();
        verify(button.activeFocus);
        keyClick(Qt.Key_Space);
        keyClick(Qt.Key_Enter);
        compare(clicks.count, 0);
        button.disabledReason = "";
        verify(!why.visible);
    }

    function test_an_icon_button_is_square_at_the_control_height() {
        const button = createTemporaryObject(iconComponent, testCase);
        const box = findChild(button, "box");
        compare(box.width, Tokens.controlHeight);
        compare(box.height, Tokens.controlHeight);
        compare(button.Accessible.name, "close");
        button.inRow = true;
        compare(box.height, Tokens.controlHeight);
        Prefs.density = "compact";
        Prefs.systemHasTouch = true;
        compare(box.width, Tokens.touchTarget, "never below the touch target under a coarse pointer");
        compare(box.height, Tokens.touchTarget);
    }

    function test_an_icon_button_without_a_label_warns() {
        ignoreWarning(/IconButton "close": no label/);
        createTemporaryObject(iconComponent, testCase, { label: "" });
    }

    function saveSheet(theme: string, density: string, contrast: string) {
        Prefs.theme = theme;
        Prefs.density = density;
        Prefs.contrast = contrast;
        const sheet = createTemporaryObject(sheetComponent, testCase);
        for (const kind of ["framed", "primary", "quiet", "destructive"]) {
            // Pressed and focused stand in for their states; only one can hold the focus at a time.
            findChild(findChild(sheet, `${kind}-pressed`), "press").opacity = 1;
        }
        findChild(sheet, "primary-focused").forceActiveFocus();
        wait(Tokens.durationBusyDelay + 50);
        grabImage(sheet).save(`buttons-sheet-${theme}-${density}-${contrast}.png`);
        verify(sheet.height > 0, `${theme} ${density} ${contrast}`);
        sheet.destroy();
    }

    // The buttons follow the one current theme, density and contrast, so the sheet is drawn once per set.
    function test_contact_sheet_of_buttons_in_both_themes_densities_and_contrasts() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        Prefs.motion = "off";
        for (const contrast of ["system", "more"]) {
            for (const theme of ["light", "dark"]) {
                saveSheet(theme, "compact", contrast);
                saveSheet(theme, "comfortable", contrast);
            }
        }
    }
}
