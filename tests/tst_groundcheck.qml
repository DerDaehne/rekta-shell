pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import DBusCounterpart
import RektaShell.Picture

// Rekta's advice on a ground (shell.md:165–191) as the module measures it, rule by rule against Rekta's own numbers,
// and the header of a picture's file as the ground reads it.
TestCase {
    id: testCase

    name: "GroundCheck"

    readonly property color lightBg: "#faf8f4"
    readonly property color lightGlass: "#d1faf8f4"
    readonly property color darkBg: "#1b1916"
    readonly property color darkGlass: "#d11b1916"

    FileFixture {
        id: files
    }

    GroundCheck {
        id: check
    }

    SignalSpy {
        id: answers

        target: check
        signalName: "measured"
    }

    Component {
        id: fileComponent

        PictureFile {}
    }

    Component {
        id: spyComponent

        SignalSpy {}
    }

    function init() {
        answers.clear();
    }

    // The answer to one measuring, waited for.
    function measured(path: string, bg: color, glass: color): var {
        const number = check.measure(path, bg, glass);
        tryVerify(() => answers.signalArguments.some(args => args[0] === number), 10000);
        return answers.signalArguments.find(args => args[0] === number)[1];
    }

    function picture(name: string, width: int, height: int, fill: color, marks: var): string {
        verify(files.writePicture(name, width, height, fill, marks), `${name} is written`);
        return files.path(name);
    }

    // Cells of 10 × 10 px on a 160 × 90 picture, `count` of them, in reading order, with a black pixel on white.
    function busyCells(count: int): string {
        const marks = [];
        for (let cell = 0; cell < count; cell++)
            marks.push({ x: cell % 16 * 10, y: Math.floor(cell / 16) * 10, width: 1, height: 1, color: "black" });
        return picture(`busy-${count}.png`, 160, 90, "white", marks);
    }

    function channelsApart(a: string, b: string): int {
        return Math.max(...[1, 3, 5].map(at => Math.abs(parseInt(a.slice(at, at + 2), 16) - parseInt(b.slice(at, at + 2), 16))));
    }

    function test_rektas_sky_gives_the_bands_and_cells_rekta_measured_on_it() {
        const sky = JSON.parse(files.text(Qt.resolvedUrl("pictures/rekta-sky.json")));
        const answer = measured(Qt.resolvedUrl("pictures/rekta-sky.webp").toString().replace("file://", ""), lightBg, lightGlass);
        verify(answer.picture);
        compare(answer.bands.length, 144);
        compare(answer.cells.length, 144);
        const bands = answer.bands.filter((band, cell) => band === sky.bands[cell]).length;
        const cells = answer.cells.filter((pair, cell) => pair[0] === sky.cells[cell][0] && pair[1] === sky.cells[cell][1]).length;
        compare(bands, 144, "every band as Rekta measured it");
        compare(cells, 144, "every cell's darkest and lightest colour as Rekta measured them");
        verify(answer.calm && answer.grey, "sky keeps the advice");
    }

    function test_eight_pixel_stripes_are_busy_in_every_cell_and_keep_the_glass_grey() {
        const marks = [];
        for (let x = 0; x < 1280; x += 16)
            marks.push({ x: x, y: 0, width: 8, height: 720, color: "black" });
        const answer = measured(picture("stripes.png", 1280, 720, "white", marks), lightBg, lightGlass);
        compare(answer.busy, 1);
        verify(!answer.calm);
        verify(answer.grey);
    }

    function test_a_saturated_gradient_tints_the_glass_and_stays_calm() {
        const marks = [];
        for (let x = 0; x < 160; x++)
            marks.push({ x: x, y: 0, width: 1, height: 90, color: Qt.hsva(x / 160 * 0.8, 1, 1, 1) });
        const answer = measured(picture("gradient.png", 160, 90, "white", marks), lightBg, lightGlass);
        verify(answer.calm);
        verify(!answer.grey, `chroma ${answer.chroma}`);
        verify(answer.chroma >= 0.05);
    }

    function test_a_quarter_of_busy_cells_is_calm_and_one_more_is_busy() {
        const quarter = measured(busyCells(36), lightBg, lightGlass);
        compare(quarter.busy, 36 / 144);
        verify(quarter.calm, "36 of 144");
        const more = measured(busyCells(37), lightBg, lightGlass);
        compare(more.busy, 37 / 144);
        verify(!more.calm, "37 of 144");
    }

    // White against #949494 holds 3.03:1, against #959595 2.995:1 (contrast() of rekta.color.js).
    function test_a_cell_is_busy_past_three_to_one_inside_and_calm_at_or_under_it() {
        const above = [];
        const under = [];
        for (let cell = 0; cell < 144; cell++) {
            above.push({ x: cell % 16 * 10, y: Math.floor(cell / 16) * 10, width: 1, height: 1, color: "#949494" });
            under.push({ x: cell % 16 * 10, y: Math.floor(cell / 16) * 10, width: 1, height: 1, color: "#959595" });
        }
        compare(measured(picture("above.png", 160, 90, "white", above), lightBg, lightGlass).busy, 1);
        compare(measured(picture("under.png", 160, 90, "white", under), lightBg, lightGlass).busy, 0);
    }

    // The light glass over #0000d6 measures a chroma of 0.0497, over #2222ff 0.0508 (oklch() of rekta.color.js): the two
    // sRGB colours nearest the line on either side.
    function test_the_glass_over_a_band_is_grey_under_a_chroma_of_0_05_and_tints_from_there_on() {
        const under = measured(picture("under-grey.png", 16, 9, "#0000d6", []), lightBg, lightGlass);
        verify(under.grey, `chroma ${under.chroma}`);
        verify(Math.abs(under.chroma - 0.04970) < 0.00001, `chroma ${under.chroma}`);
        const over = measured(picture("over-grey.png", 16, 9, "#2222ff", []), lightBg, lightGlass);
        verify(!over.grey, `chroma ${over.chroma}`);
        verify(Math.abs(over.chroma - 0.05081) < 0.00001, `chroma ${over.chroma}`);
    }

    // Stored 32 × 16 with its left half black and an orientation that turns it upright: shown black above white.
    function test_a_picture_is_measured_upright_as_its_orientation_shows_it() {
        const answer = measured(Qt.resolvedUrl("pictures/turned-32x16.jpg").toString().replace("file://", ""), lightBg, lightGlass);
        const dark = band => parseInt(band.slice(1, 3), 16) < 0x20;
        verify(answer.bands.slice(0, 16).every(dark), "the top row is black from edge to edge");
        verify(!answer.bands.slice(128).some(dark), "the bottom row is white");
    }

    function test_a_cell_that_a_small_picture_leaves_empty_takes_the_pixel_under_its_centre() {
        const one = measured(picture("one.png", 1, 1, "#336699", []), lightBg, lightGlass);
        verify(one.bands.every(band => band === "#336699"), "1 × 1: every band is its pixel");
        verify(one.cells.every(pair => pair[0] === "#336699" && pair[1] === "#336699"), "1 × 1: every cell is its pixel");

        // Each column of 100 px is #000000 on its left half and #ffffff from its centre on.
        const halves = [];
        for (let column = 0; column < 16; column++)
            halves.push({ x: column * 100 + 50, y: 0, width: 50, height: 1, color: "white" });
        const wide = measured(picture("wide.png", 1600, 1, "black", halves), lightBg, lightGlass);
        compare(wide.bands.slice(0, 16).filter(band => band === "#808080").length, 16, "1600 × 1: the top row averages its pixels");
        compare(wide.cells[0], ["#000000", "#ffffff"]);
        compare(wide.bands.slice(16).filter(band => band === "#ffffff").length, 128, "1600 × 1: the rows below take the pixel under each centre");

        const tall = measured(picture("tall.png", 1, 2, "#ff0000", [{ x: 0, y: 1, width: 1, height: 1, color: "#0000ff" }]), lightBg, lightGlass);
        compare(tall.bands.slice(0, 64).filter(band => band === "#ff0000").length, 64, "1 × 2: the four rows from the top take the top pixel");
        compare(tall.bands.slice(64).filter(band => band === "#0000ff").length, 80, "1 × 2: the five rows from the middle take the bottom pixel");
    }

    function test_transparent_lines_are_calm_over_a_light_bg_and_busy_over_a_dark_one() {
        const marks = [];
        for (let x = 0; x < 160; x += 4)
            marks.push({ x: x, y: 0, width: 1, height: 90, color: "transparent" });
        const lines = picture("lines.png", 160, 90, "white", marks);
        const light = measured(lines, lightBg, lightGlass);
        compare(light.busy, 0, "over the light bg the lines are as light as the picture");
        compare(light.cells[0][0], "#faf8f4", "a transparent pixel is the bg it shows");
        const dark = measured(lines, darkBg, darkGlass);
        compare(dark.busy, 1, "over the dark bg every cell holds dark lines on white");
        compare(dark.cells[0][0], "#1b1916");
    }

    function test_a_half_transparent_pixel_is_laid_over_the_bg_in_srgb() {
        const answer = measured(picture("half.png", 1, 1, Qt.rgba(1, 0, 0, 128 / 255), []), "#0000ff", lightGlass);
        compare(answer.bands[0], "#80007f");
    }

    function test_a_file_that_holds_no_picture_is_answered_as_none() {
        verify(files.write("notes.png", "not a picture"));
        compare(measured(files.path("notes.png"), lightBg, lightGlass), { picture: false });
        compare(measured(files.path("gone.png"), lightBg, lightGlass), { picture: false });
    }

    function test_the_measuring_runs_off_the_gui_thread_and_each_answer_carries_its_number() {
        const first = check.measure(busyCells(37), lightBg, lightGlass);
        const second = check.measure(busyCells(1), lightBg, lightGlass);
        compare(answers.count, 0, "nothing waits for it");
        verify(second > first);
        tryCompare(answers, "count", 2);
        const busyOf = number => answers.signalArguments.find(args => args[0] === number)[1].busy;
        compare(busyOf(first), 37 / 144);
        compare(busyOf(second), 1 / 144);
    }

    function test_the_file_dialog_filter_names_the_pictures_qt_reads() {
        for (const pattern of ["*.png", "*.jpg", "*.webp"])
            verify(check.patterns.includes(pattern), pattern);
    }

    function test_a_local_url_from_a_dialog_gives_its_path_and_another_none() {
        compare(check.pathOf("file:///srv/pictures/a%20lake%23one.jpg"), "/srv/pictures/a lake#one.jpg");
        compare(check.pathOf("https://example.com/lake.jpg"), "");
    }

    function test_a_picture_file_reads_its_size_off_the_gui_thread_from_the_header() {
        const file = createTemporaryObject(fileComponent, testCase, { path: Qt.resolvedUrl("pictures/blue-32x16.png").toString().replace("file://", "") });
        compare(file.status, PictureFile.Reading, "nothing waits for it");
        tryCompare(file, "status", PictureFile.Ready);
        compare(file.size, Qt.size(32, 16));
        verify(!file.turned);
        verify(/^image:\/\/ground\/\d+$/.test(file.url.toString()), "a number, never the path");
        compare(file.url, createTemporaryObject(fileComponent, testCase, { path: file.path }).url, "the same one for the same path");
    }

    function test_a_picture_file_whose_orientation_turns_it_says_so_and_keeps_its_stored_size() {
        const file = createTemporaryObject(fileComponent, testCase, { path: Qt.resolvedUrl("pictures/turned-32x16.jpg").toString().replace("file://", "") });
        tryCompare(file, "status", PictureFile.Ready);
        compare(file.size, Qt.size(32, 16));
        verify(file.turned);
    }

    function test_a_picture_file_tells_a_missing_file_from_one_without_a_picture() {
        verify(files.write("notes.png", "not a picture"));
        const missing = createTemporaryObject(fileComponent, testCase, { path: files.path("gone.png") });
        tryCompare(missing, "status", PictureFile.Missing);
        const unreadable = createTemporaryObject(fileComponent, testCase, { path: files.path("notes.png") });
        tryCompare(unreadable, "status", PictureFile.Unreadable);
        verify(unreadable.size.width < 1, "no size without a picture");
    }

    function test_a_picture_file_whose_header_names_no_pixels_is_unreadable() {
        verify(files.write("fine.svg", '<svg xmlns="http://www.w3.org/2000/svg" width="0.4" height="0.3"></svg>'));
        const file = createTemporaryObject(fileComponent, testCase, { path: files.path("fine.svg") });
        tryCompare(file, "status", PictureFile.Unreadable);
    }

    function test_a_picture_just_over_qts_allocation_limit_is_measured_as_the_picture_it_is_data() {
        return [
            { tag: "528 × 512", width: 528, height: 512 },
            { tag: "600 × 600", width: 600, height: 600 },
            { tag: "1023 × 1025", width: 1023, height: 1025 },
            { tag: "1000 × 1000", width: 1000, height: 1000 }
        ];
    }

    function test_a_picture_just_over_qts_allocation_limit_is_measured_as_the_picture_it_is(data) {
        verify(files.writePicture("photo.jpg", data.width, data.height, "#336699", [{ x: 0, y: 0, width: data.width / 2, height: data.height, color: "#ffffff" }]));
        const before = files.setAllocationLimit(1);
        try {
            const answer = measured(files.path("photo.jpg"), lightBg, lightGlass);
            verify(answer.picture, `${data.width} × ${data.height} under a limit of 1 MB`);
            compare(answer.cells.length, 144);
        } finally {
            files.setAllocationLimit(before);
        }
    }

    function test_a_path_set_later_overtakes_a_header_still_being_read() {
        const first = Qt.resolvedUrl("pictures/blue-32x16.png").toString().replace("file://", "");
        const file = createTemporaryObject(fileComponent, testCase, { path: first });
        const reads = createTemporaryObject(spyComponent, testCase, { target: file, signalName: "read" });
        file.path = files.path("gone.png");
        tryCompare(file, "status", PictureFile.Missing);
        // The first header was asked for before this whole picture, so it has been read by the time this one is measured.
        measured(first, lightBg, lightGlass);
        compare(reads.count, 2, "reading the second, then its answer; the first one's never lands");
        compare(file.status, PictureFile.Missing);
        file.path = "";
        compare(file.status, PictureFile.Null);
        compare(file.url.toString(), "");
    }
}
