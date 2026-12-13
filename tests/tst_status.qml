pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import "ContactSheets.js" as ContactSheets
import "Glide.js" as Glide

TestCase {
    id: testCase

    name: "DataAndStatus"
    // Objects created inside an invisible test case are never rendered, so contact sheets would stay empty.
    visible: true
    when: windowShown
    width: 1000
    height: 600

    Component {
        id: tagComponent

        StatusTag {}
    }

    Component {
        id: meterComponent

        Meter {
            width: 300
            label: "disk"
            value: 0.81
            valueText: "81%"
        }
    }

    Component {
        id: progressComponent

        Progress {
            width: 300
        }
    }

    Component {
        id: busyComponent

        BusyLine {
            width: 300
        }
    }

    Component {
        id: largeComponent

        BusyLineLarge {
            width: 1000
            y: 100
            text: "starting"
        }
    }

    Component {
        id: dotsComponent

        Dots {
            width: 400
            text: "signing in"
        }
    }

    Component {
        id: sheetComponent

        // Every data and status element on the current theme's ground; the moving ones stand still for a stable image.
        Rectangle {
            width: 480
            height: column.height + 2 * Tokens.spaceL
            color: Tokens.color.bg

            Column {
                id: column

                x: Tokens.spaceL
                y: Tokens.spaceL
                width: parent.width - 2 * Tokens.spaceL
                spacing: Tokens.spaceL

                Row {
                    spacing: Tokens.spaceM

                    Repeater {
                        model: ["info", "success", "warning", "error", ""]

                        delegate: StatusTag {
                            required property string modelData

                            status: modelData
                        }
                    }
                }

                Meter { width: parent.width; label: "storage"; value: 0.42; valueText: "42%" }
                Meter { width: parent.width; label: "disk"; value: 0.93; valueText: "93%"; status: "warning" }
                Progress { width: parent.width; value: 0.6; label: "copying" }
                Progress { width: parent.width }
                BusyLine { width: parent.width; shown: true }
                Dots { width: parent.width; text: "installing" }
                Item {
                    width: parent.width
                    height: 80 + Tokens.spaceS

                    BusyLineLarge { y: 80; width: parent.width; text: "starting" }
                }
            }
        }
    }

    function cleanup() {
        Prefs.motion = "system";
        Prefs.theme = "system";
        Tokens.moreContrast = false;
    }

    function test_a_tag_shows_each_status_square_and_word() {
        const expected = [
            ["info", Tokens.color.statusInfoFull, "active"],
            ["success", Tokens.color.statusSuccessFull, "done"],
            ["warning", Tokens.color.statusWarningFull, "waiting"],
            ["error", Tokens.color.statusErrorFull, "failed"],
            ["", Tokens.color.textContrastMedium, "idle"]
        ];
        for (const [status, mark, word] of expected) {
            const tag = createTemporaryObject(tagComponent, testCase, { status: status });
            compare(tag.mark, mark, status);
            compare(tag.word, word, status);
            compare(tag.Accessible.name, word, status);
        }
    }

    function test_a_tag_is_a_square_and_a_word_without_a_fill() {
        const tag = createTemporaryObject(tagComponent, testCase, { status: "error" });
        const mark = findChild(tag, "mark");
        compare(mark.width, Geometry.tagMark);
        compare(mark.height, Geometry.tagMark);
        compare(mark.radius, 0);
        compare(tag.children.length, 2, "the square and the word, no surface");
        compare(tag.width, Geometry.tagMark + Geometry.tagGap + findChild(tag, "word").width, "nothing around them");
        verify(!findChild(tag, "edge").visible, "on the ground it has no edge");
    }

    function test_in_the_ink_toast_under_more_contrast_a_status_square_keeps_its_colour_and_its_edge() {
        Tokens.moreContrast = true;
        const tag = createTemporaryObject(tagComponent, testCase, { status: "warning", inInkToast: true });
        const edge = findChild(tag, "edge");
        compare(findChild(tag, "mark").color, Tokens.color.statusWarningFull);
        verify(edge.visible);
        compare(edge.border.color, tag.ink);
    }

    function test_a_meter_fills_in_ink_or_in_the_status_it_means() {
        const meter = createTemporaryObject(meterComponent, testCase);
        const fill = findChild(meter, "fill");
        tryCompare(fill, "width", 300 * 0.81);
        compare(fill.color, Tokens.color.textPrimary);
        meter.status = "warning";
        meter.valueWords = "81%, nearly full";
        compare(fill.color, Tokens.color.statusWarningFull);
        compare(meter.Accessible.description, "81%, nearly full");
    }

    function test_a_known_progress_fills_to_its_value_under_its_label_and_percentage() {
        const progress = createTemporaryObject(progressComponent, testCase, { value: 0.25, label: "copying" });
        verify(progress.known);
        tryCompare(findChild(progress, "fill"), "width", 75);
        const percent = findChild(progress, "percent");
        compare(percent.text, "25%");
        verify(percent.parent.visible);
        compare(progress.Accessible.description, "25%");
    }

    function test_an_unknown_progress_runs_and_stands_still_under_reduced_motion() {
        const progress = createTemporaryObject(progressComponent, testCase);
        verify(!progress.known);
        const segment = findChild(progress, "segment");
        const before = segment.x;
        tryVerify(() => segment.x !== before, Tokens.durationBusy, "the segment moves");
        compare(segment.width, 300 * Tokens.busySegment);
        Prefs.motion = "off";
        compare(segment.width, 300);
        compare(segment.x, 0);
    }

    function test_the_busy_line_waits_for_busy_delay_and_stays_for_busy_min() {
        const line = createTemporaryObject(busyComponent, testCase);
        const steps = Glide.record(line, "shown");
        const began = Date.now();
        line.busy = true;
        verify(!line.shown, "not at once");
        tryCompare(line, "shown", true, Tokens.durationBusyDelay * 2);
        line.busy = false;
        verify(line.shown, "still there right after the work ended");
        tryCompare(line, "shown", false, Tokens.durationBusyMin * 2);
        compare(steps.map(step => step.value), [true, false]);
        verify(steps[0].at - began >= Tokens.durationBusyDelay / 2, "not before busy-delay");
        verify(steps[1].at - steps[0].at >= Tokens.durationBusyMin / 2, "stays for busy-min");
    }

    function test_quick_work_never_shows_the_busy_line() {
        const line = createTemporaryObject(busyComponent, testCase);
        const shows = Glide.record(line, "shown");
        const began = Date.now();
        line.busy = true;
        wait(Tokens.durationBusyDelay / 3);
        const worked = Date.now() - began;
        line.busy = false;
        wait(Tokens.durationBusyDelay);
        // A wait stretched by load to busy-delay is no quick work, and Qt may fire a coarse timer up to 5 % early.
        verify(shows.length === 0 || worked >= 0.95 * Tokens.durationBusyDelay, `it showed after ${worked} ms of work`);
    }

    function test_under_reduced_motion_the_busy_line_stands_at_full_width_in_medium_contrast() {
        Prefs.motion = "off";
        const line = createTemporaryObject(busyComponent, testCase);
        const segmentTrack = findChild(line, "busySegment");
        const segment = findChild(line, "segment");
        compare(segmentTrack.ink, Tokens.color.textContrastMedium);
        compare(segment.width, 300);
        compare(segment.x, 0);
    }

    function test_the_large_busy_line_is_as_thick_as_space_s_with_its_segment_on_the_track() {
        const line = createTemporaryObject(largeComponent, testCase);
        const track = findChild(line, "busySegment");
        const segment = findChild(line, "segment");
        compare(line.height, Tokens.spaceS);
        compare(track.x, (1 - Tokens.busyLargeTrack) / 2 * 1000);
        compare(track.width, Tokens.busyLargeTrack * 1000);
        compare(track.height, Tokens.spaceS);
        compare(segment.width, track.width * Tokens.busySegment);
        const steps = Glide.record(segment, "position");
        tryVerify(() => steps.length > 2, Tokens.durationBusy, "the segment runs");
        for (const step of steps)
            verify(step.value >= Tokens.busyFrom && step.value <= Tokens.busyTo, `${step.value} lies on the run`);
        verify(steps[steps.length - 1].value > steps[0].value, "it runs forward");
        compare(segment.x, segment.position * track.width, "its place follows its leading edge");
    }

    function test_the_large_busy_line_runs_from_left_to_right_also_when_mirrored() {
        const line = createTemporaryObject(largeComponent, testCase, { "LayoutMirroring.enabled": true, "LayoutMirroring.childrenInherit": true });
        const track = findChild(line, "busySegment");
        const segment = findChild(line, "segment");
        const steps = Glide.record(segment, "position");
        tryVerify(() => steps.length > 2, Tokens.durationBusy, "the segment runs");
        verify(steps[steps.length - 1].value > steps[0].value, "forward");
        compare(segment.x, segment.position * track.width);
        compare(track.x, (1 - Tokens.busyLargeTrack) / 2 * 1000);
        compare(segment.mapToItem(line, 0, 0).x, track.x + segment.x, "in the line's own left-to-right frame");
    }

    function test_under_reduced_motion_the_large_busy_line_stands_whole_in_medium_contrast_and_the_word_keeps_its_ink() {
        Prefs.motion = "off";
        const line = createTemporaryObject(largeComponent, testCase);
        const track = findChild(line, "busySegment");
        const segment = findChild(line, "segment");
        compare(track.ink, Tokens.color.textContrastMedium);
        compare(segment.width, Tokens.busyLargeTrack * 1000);
        compare(segment.x, 0);
        compare(findChild(line, "word").color, Tokens.color.textPrimary);
    }

    function test_the_large_busy_line_does_nothing_while_it_is_hidden_and_runs_the_moment_it_shows() {
        const line = createTemporaryObject(largeComponent, testCase, { visible: false });
        const segment = findChild(line, "segment");
        const steps = Glide.record(segment, "position");
        waitForRendering(line);
        waitForRendering(line);
        compare(steps.length, 0);
        line.visible = true;
        tryVerify(() => steps.length > 0, Tokens.durationBusy, "it runs once shown");
    }

    function test_the_large_busy_line_is_a_progress_bar_named_by_its_word_above_it_without_taking_room() {
        const line = createTemporaryObject(largeComponent, testCase);
        const word = findChild(line, "word");
        compare(line.Accessible.role, Accessible.ProgressBar);
        compare(line.Accessible.name, "starting");
        compare(word.text, "starting");
        verify(word.visible);
        compare(word.width, 1000);
        compare(word.horizontalAlignment, Text.AlignHCenter);
        compare(word.font.weight, Tokens.fontWeightLight);
        compare(word.y + word.height, -Tokens.spaceL);
        compare(line.implicitHeight, Tokens.spaceS);
    }

    function test_the_large_busy_line_without_a_word_has_no_name_and_no_word() {
        const line = createTemporaryObject(largeComponent, testCase, { text: "" });
        compare(line.Accessible.name, "");
        verify(!findChild(line, "word").visible);
    }

    function test_the_dots_fly_one_after_another() {
        const dots = createTemporaryObject(dotsComponent, testCase);
        const all = Array.from(dots.children).filter(child => child.position !== undefined);
        compare(all.length, Geometry.dotCount);
        tryVerify(() => all[0].position > all[4].position && all[0].opacity > 0, Tokens.durationDots, "the first dot leads, visible");
    }

    function test_under_reduced_motion_the_dots_stand_still_in_the_middle_with_words() {
        Prefs.motion = "off";
        const dots = createTemporaryObject(dotsComponent, testCase);
        const all = Array.from(dots.children).filter(child => child.position !== undefined);
        for (const dot of all) {
            compare(dot.x, 200 - Geometry.dotRestOffset + dot.index * Geometry.dotRestSpacing);
            compare(dot.opacity, 1);
        }
        const words = Array.from(dots.children).find(child => child.text === "signing in");
        verify(words.visible);
    }

    // The elements follow the one current theme, so the sheet is drawn once per theme.
    function test_contact_sheet_of_data_and_status_in_both_themes() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        Prefs.motion = "off";
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const sheet = createTemporaryObject(sheetComponent, testCase);
            waitForRendering(sheet);
            grabImage(sheet).save(`status-sheet-${theme}.png`);
            verify(sheet.height > 0, theme);
            sheet.destroy();
        }
    }
}
