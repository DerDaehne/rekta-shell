pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import RektaShell.Picture
import Settings

TestCase {
    id: testCase

    name: "Backdrop"
    visible: true
    when: windowShown
    width: 800
    height: 600

    Component {
        id: backdropComponent

        Backdrop {
            width: 1920
            height: 1080
        }
    }

    Component {
        id: skyComponent

        Sky {}
    }

    Component {
        id: ownComponent

        OwnPicture {}
    }

    // The picture as the modules install it: the backgrounds lie on XDG_DATA_DIRS.
    Sky {
        id: sky
    }

    function cleanup() {
        Prefs.theme = "system";
    }

    function pictureOf(backdrop: Item): Image {
        return findChild(backdrop, "picture");
    }

    function skyBackdrop(width: real, height: real, ratio: real): Backdrop {
        return createTemporaryObject(backdropComponent, testCase, {
            width: width,
            height: height,
            devicePixelRatio: ratio,
            picture: sky.url,
            pictureSize: sky.size
        });
    }

    function test_sky_lies_on_the_data_path_and_its_name_gives_its_size() {
        verify(sky.found, `no ${sky.path} on the data path`);
        verify(sky.url.toString().endsWith("/share/wallpapers/rekta-sky/contents/images/1920x1080.webp"));
        compare(sky.size, Qt.size(1920, 1080));
    }

    function test_qt_reads_the_webp_of_sky() {
        const backdrop = skyBackdrop(1920, 1080, 1);
        tryCompare(pictureOf(backdrop), "status", Image.Ready);
    }

    function test_the_picture_is_read_as_large_as_it_covers_the_screen_in_device_pixels_never_larger_than_the_file() {
        const screens = [[1366, 768, 1, 1366, 768], [1920, 1080, 1, 1920, 1080], [3840, 2160, 1, 1920, 1080], [1080, 1920, 1, 1920, 1080], [1280, 720, 1.25, 1600, 900]];
        for (const [width, height, ratio, decodedWidth, decodedHeight] of screens) {
            const picture = pictureOf(skyBackdrop(width, height, ratio));
            tryCompare(picture, "status", Image.Ready);
            // A raster picture's implicit size is the pixels it was read at.
            compare(Qt.size(picture.implicitWidth, picture.implicitHeight), Qt.size(decodedWidth, decodedHeight), `${width}x${height} at ${ratio}`);
        }
    }

    function test_the_picture_covers_the_backdrop_cropped_about_its_centre_never_stretched_or_bordered() {
        for (const [width, height] of [[1920, 1080], [1080, 1920], [3440, 1440]]) {
            const backdrop = skyBackdrop(width, height, 1);
            const picture = pictureOf(backdrop);
            tryCompare(picture, "status", Image.Ready);
            compare(Qt.rect(picture.x, picture.y, picture.width, picture.height), Qt.rect(0, 0, width, height));
            verify(picture.paintedWidth >= width && picture.paintedHeight >= height, `${width}x${height}: it covers`);
            fuzzyCompare(picture.paintedWidth / picture.paintedHeight, 1920 / 1080, 0.002, `${width}x${height}: not stretched`);
            compare(picture.horizontalAlignment, Image.AlignHCenter);
            compare(picture.verticalAlignment, Image.AlignVCenter);
        }
    }

    function test_the_picture_is_read_off_the_gui_thread_and_the_backdrop_settles_once_it_stands() {
        const backdrop = skyBackdrop(1111, 625, 1);
        compare(pictureOf(backdrop).status, Image.Loading, "nothing waits for it");
        verify(!backdrop.settled);
        tryVerify(() => backdrop.settled);
        compare(backdrop.pictureStatus, Image.Ready);
    }

    function test_a_picture_read_again_for_another_scale_stays_drawn_until_the_new_read_stands() {
        const backdrop = skyBackdrop(320, 180, 1);
        const picture = pictureOf(backdrop);
        tryCompare(picture, "status", Image.Ready);
        const drawn = grabImage(backdrop).pixel(160, 90);
        verify(!Qt.colorEqual(drawn, Tokens.color.bg), "the picture is drawn");
        backdrop.devicePixelRatio = 1.5;
        compare(picture.status, Image.Loading, "read again at 480x270");
        verify(Qt.colorEqual(grabImage(backdrop).pixel(160, 90), drawn), "the first read stays drawn, never bg");
        tryCompare(picture, "status", Image.Ready);
        compare(picture.implicitWidth, 480);
    }

    function test_two_screens_of_one_size_share_one_read_picture_and_another_size_reads_its_own() {
        const first = skyBackdrop(1234, 694, 1);
        tryCompare(pictureOf(first), "status", Image.Ready);
        const second = skyBackdrop(1234, 694, 1);
        compare(pictureOf(second).status, Image.Ready, "taken from the image cache at once, not read again");
        verify(second.settled);
        compare(pictureOf(skyBackdrop(1236, 695, 1)).status, Image.Loading);
    }

    function test_a_picture_takes_the_place_of_the_echo_and_without_one_there_is_no_picture_element() {
        const backdrop = skyBackdrop(1920, 1080, 1);
        compare(echoOf(backdrop), null);
        verify(pictureOf(backdrop) !== null);
        backdrop.picture = "";
        compare((backdrop.children[1] as Loader).item, null, "the picture element goes");
        verify(echoOf(backdrop) !== null);
        verify(backdrop.settled);
    }

    function test_a_picture_qt_cannot_read_settles_and_leaves_bg_alone() {
        const notAPicture = sky.url.toString().replace("contents/images/1920x1080.webp", "metadata.json");
        const backdrop = createTemporaryObject(backdropComponent, testCase, { picture: notAPicture, pictureSize: sky.size });
        tryVerify(() => backdrop.settled);
        compare(backdrop.pictureStatus, Image.Error);
        compare(backdrop.color, Tokens.color.bg);
        compare(echoOf(backdrop), null, "the echo does not stand in for it");
    }

    function test_sky_says_once_why_a_ground_of_sky_stays_plain_and_nothing_while_it_is_another_ground() {
        const missing = createTemporaryObject(skyComponent, testCase, { path: "wallpapers/rekta-none/contents/images/1920x1080.webp" });
        verify(!missing.found);
        verify(!missing.reported, "nothing while sky is not the ground");
        ignoreWarning("rekta-shell: the ground sky shows bg alone: no wallpapers/rekta-none/contents/images/1920x1080.webp on the data path");
        failOnWarning(/the ground sky/);
        missing.chosen = true;
        verify(missing.reported);
        missing.chosen = false;
        missing.chosen = true;
        missing.report("it cannot be read");
        const found = createTemporaryObject(skyComponent, testCase, { chosen: true });
        verify(!found.reported, "a picture that is there says nothing");
    }

    function test_a_missing_sky_chosen_from_the_start_says_so_at_once() {
        ignoreWarning(/the ground sky shows bg alone: no wallpapers\/rekta-none/);
        const missing = createTemporaryObject(skyComponent, testCase, { path: "wallpapers/rekta-none/contents/images/1920x1080.webp", chosen: true });
        verify(missing.reported);
    }

    function test_a_picture_turned_by_its_orientation_is_read_in_its_stored_turn_no_larger_than_it_covers_and_shown_upright() {
        const backdrop = createTemporaryObject(backdropComponent, testCase, {
            width: 8,
            height: 16,
            picture: Qt.resolvedUrl("pictures/turned-32x16.jpg"),
            pictureSize: Qt.size(32, 16),
            pictureTurned: true
        });
        compare(backdrop.decodeSize, Qt.size(16, 8), "half the stored 32 × 16 covers 8 × 16 once turned");
        const picture = pictureOf(backdrop);
        tryCompare(picture, "status", Image.Ready);
        compare(Qt.size(picture.implicitWidth, picture.implicitHeight), Qt.size(8, 16), "read at 16 × 8, then turned upright");
    }

    function test_an_own_picture_turned_by_its_orientation_is_shown_upright_through_its_own_reader() {
        const own = createTemporaryObject(ownComponent, testCase, { chosen: true, path: Qt.resolvedUrl("pictures/turned-32x16.jpg").toString().replace("file://", "") });
        tryCompare(own, "status", PictureFile.Ready);
        const backdrop = createTemporaryObject(backdropComponent, testCase, { width: 8, height: 16, picture: own.url, pictureSize: own.size, pictureTurned: own.turned });
        const picture = pictureOf(backdrop);
        tryCompare(picture, "status", Image.Ready);
        compare(Qt.size(picture.implicitWidth, picture.implicitHeight), Qt.size(8, 16), "read at 16 × 8, then turned upright");
    }

    function test_nothing_is_read_until_the_size_of_the_picture_is_known_and_the_backdrop_settles_only_once_it_stands() {
        const backdrop = createTemporaryObject(backdropComponent, testCase, { width: 322, height: 181, picture: sky.url });
        const picture = pictureOf(backdrop);
        compare(picture.source.toString(), "", "no size, nothing read");
        compare(picture.status, Image.Null);
        verify(!backdrop.settled, "a picture still to be read keeps it unsettled");
        backdrop.pictureSize = sky.size;
        compare(picture.status, Image.Loading);
        verify(!backdrop.settled);
        tryVerify(() => backdrop.settled);
        compare(picture.implicitWidth, 322);
    }

    // As Ground hands it over: Qt alone would read the 32 × 16 file at 200 × 100 to cover 100 × 100.
    function test_an_own_picture_is_read_as_large_as_it_covers_the_backdrop_and_never_larger_than_its_file() {
        const own = createTemporaryObject(ownComponent, testCase, { chosen: true, path: Qt.resolvedUrl("pictures/blue-32x16.png").toString().replace("file://", "") });
        tryCompare(own, "status", PictureFile.Ready);
        for (const [side, decoded] of [[8, Qt.size(16, 8)], [100, Qt.size(32, 16)]]) {
            const backdrop = createTemporaryObject(backdropComponent, testCase, { width: side, height: side, picture: own.url, pictureSize: own.size, pictureTurned: own.turned });
            const picture = pictureOf(backdrop);
            tryCompare(picture, "status", Image.Ready);
            compare(Qt.size(picture.implicitWidth, picture.implicitHeight), decoded, `${side} × ${side}`);
        }
    }

    function test_a_picture_that_cannot_be_decoded_fails_without_its_path_in_any_log_line() {
        const own = createTemporaryObject(ownComponent, testCase, { chosen: true, path: Qt.resolvedUrl("pictures/corrupt-32x16.png").toString().replace("file://", "") });
        tryCompare(own, "status", PictureFile.Ready);
        failOnWarning(/corrupt-32x16/);
            const backdrop = createTemporaryObject(backdropComponent, testCase, { width: 100, height: 100, picture: own.url, pictureSize: own.size });
        tryCompare(backdrop, "pictureStatus", Image.Error);
        verify(backdrop.settled);
    }

    function test_the_own_picture_is_shown_until_its_header_says_there_is_none_and_says_why_once() {
        const own = createTemporaryObject(ownComponent, testCase, { path: Qt.resolvedUrl("pictures/blue-32x16.png").toString().replace("file://", "") });
        compare(own.url.toString(), "", "nothing while another ground is chosen");
        own.chosen = true;
        verify(/^image:\/\/ground\/\d+$/.test(own.url.toString()), "shown while its header is read, by a number and never its path");
        tryCompare(own, "status", PictureFile.Ready);
        compare(own.size, Qt.size(32, 16));
        verify(!own.reported, "a picture that is there says nothing");

        failOnWarning(/the ground picture/);
        ignoreWarning("rekta-shell: the ground picture shows bg alone: its file is missing");
        own.path = "/nonexistent/lake.jpg";
        tryCompare(own, "status", PictureFile.Missing);
        compare(own.url.toString(), "", "a missing file leaves bg");
        tryVerify(() => own.reported);
        own.report("its picture cannot be read");
    }

    function test_the_own_picture_says_why_it_stays_plain_without_a_picture_in_its_file_or_without_a_path() {
        ignoreWarning("rekta-shell: the ground picture shows bg alone: its file holds no picture Qt can read");
        const unreadable = createTemporaryObject(ownComponent, testCase, { chosen: true, path: sky.url.toString().replace("file://", "").replace("contents/images/1920x1080.webp", "metadata.json") });
        tryVerify(() => unreadable.reported);
        compare(unreadable.url.toString(), "");
        ignoreWarning("rekta-shell: the ground picture shows bg alone: no picture is set");
        const none = createTemporaryObject(ownComponent, testCase, { chosen: true });
        tryVerify(() => none.reported);
    }

    function overlap(a: rect, b: rect): bool {
        return a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.height && b.y < a.y + a.height;
    }

    function echoOf(backdrop: Item): Echo {
        return findChild(backdrop, "echo");
    }

    function test_cells_are_the_tile_unit_at_every_screen_width() {
        const echo = createTemporaryObject(echoComponent, testCase);
        compare(echo.cell, Tokens.tileUnit);
    }

    function test_the_echo_is_four_cells_wide_and_three_high_with_space_s_between() {
        const echo = createTemporaryObject(echoComponent, testCase);
        compare(echo.width, 4 * Tokens.tileUnit + 3 * Tokens.spaceS);
        compare(echo.height, 3 * Tokens.tileUnit + 2 * Tokens.spaceS);
    }

    function test_the_pattern_is_six_tiles_wide_one_one_tall_one_wide() {
        const echo = createTemporaryObject(echoComponent, testCase);
        const size = echo.pattern.map(tile => `${tile.columns}x${tile.rows}`);
        compare(size.join(" "), "2x1 1x1 1x1 1x2 1x1 2x1");
    }

    function test_no_two_tiles_overlap_and_all_lie_inside_the_echo() {
        const echo = createTemporaryObject(echoComponent, testCase);
        const boxes = echo.pattern.map(tile => echo.tileRect(tile));
        for (let i = 0; i < boxes.length; i++) {
            verify(boxes[i].x + boxes[i].width <= echo.width && boxes[i].y + boxes[i].height <= echo.height);
            for (let j = i + 1; j < boxes.length; j++)
                verify(!overlap(boxes[i], boxes[j]), `tiles ${i} and ${j} overlap`);
        }
    }

    function test_a_tile_of_one_cell_is_a_cell_in_size_and_a_tall_one_spans_two_rows_and_the_gap() {
        const echo = createTemporaryObject(echoComponent, testCase);
        const small = echo.tileRect(echo.pattern[1]);
        compare(small.width, Tokens.tileUnit);
        compare(small.height, Tokens.tileUnit);
        compare(echo.tileRect(echo.pattern[3]).height, 2 * Tokens.tileUnit + Tokens.spaceS);
    }

    function test_the_tiles_are_surface_mixed_70_percent_into_bg() {
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const echo = createTemporaryObject(echoComponent, testCase);
            const surface = Tokens.color.surface;
            const bg = Tokens.color.bg;
            fuzzyCompare(echo.tint.r, 0.7 * surface.r + 0.3 * bg.r, 0.005);
            fuzzyCompare(echo.tint.g, 0.7 * surface.g + 0.3 * bg.g, 0.005);
            fuzzyCompare(echo.tint.b, 0.7 * surface.b + 0.3 * bg.b, 0.005);
            compare(echo.tint.a, 1, "no further opacity");
        }
    }

    function test_the_echo_stands_space_xl_from_the_right_edge_and_space_xl_above_the_app_bar() {
        const backdrop = createTemporaryObject(backdropComponent, testCase);
        const echo = echoOf(backdrop);
        compare(echo.x + echo.width, backdrop.width - Tokens.spaceXl);
        compare(echo.y + echo.height, backdrop.height - Tokens.appbarHeight - Tokens.spaceXl);
    }

    function test_the_cell_is_the_same_on_a_wide_and_a_narrow_backdrop() {
        const wide = createTemporaryObject(backdropComponent, testCase, { width: 3072, height: 1728 });
        const narrow = createTemporaryObject(backdropComponent, testCase, { width: 1080, height: 1920 });
        compare(echoOf(wide).cell, Tokens.tileUnit);
        compare(echoOf(narrow).cell, Tokens.tileUnit);
    }

    function test_a_solid_backdrop_is_bg_alone_without_an_echo() {
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const backdrop = createTemporaryObject(backdropComponent, testCase, { solid: true });
            compare(backdrop.color, Tokens.color.bg);
            compare(echoOf(backdrop), null);
            compare(backdrop.children.length, 2, "only the loaders");
            compare(backdrop.children[0].item, null);
            compare(backdrop.children[1].item, null, "no picture element");
        }
    }

    function test_the_backdrop_is_bg_and_follows_the_theme_live() {
        const backdrop = createTemporaryObject(backdropComponent, testCase);
        Prefs.theme = "light";
        compare(backdrop.color, Tokens.light.bg);
        const before = String(echoOf(backdrop).tint);
        Prefs.theme = "dark";
        compare(backdrop.color, Tokens.dark.bg);
        verify(String(echoOf(backdrop).tint) !== before);
    }

    Component {
        id: echoComponent

        Echo {}
    }
}
