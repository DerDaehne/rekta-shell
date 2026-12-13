import QtQuick
import QtTest
import Settings
import Start

TestCase {
    name: "PanelTiles"

    Component {
        id: layersComponent

        Layers {}
    }

    function test_the_areas_stand_in_the_order_of_the_grid() {
        compare(PanelTiles.areas.map(area => area.key), ["sound", "network", "bluetooth", "doNotDisturb", "battery", "display", "session"]);
        compare(PanelTiles.areas.map(area => area.name), ["ton", "netz", "bluetooth", "nicht stören", "akku", "anzeige", "sitzung"]);
    }

    function test_the_sizes_use_the_words_and_units_of_the_starts_tiles() {
        compare(PanelTiles.sizes.length, 2);
        for (let k = 0; k < 2; k++) {
            compare(PanelTiles.sizes[k].name, Rules.pinSizes[k].name);
            compare(PanelTiles.sizes[k].columns, Rules.pinSizes[k].columns);
        }
    }

    function test_a_tile_is_wide_only_when_its_key_is_listed() {
        compare(PanelTiles.columnsOf(["sound"], "sound"), 2);
        compare(PanelTiles.columnsOf(["sound"], "network"), 1);
        compare(PanelTiles.columnsOf([], "sound"), 1);
    }

    function test_anything_but_a_list_makes_no_tile_wide() {
        for (const wrong of ["sound", { sound: true }, null, undefined, 3])
            compare(PanelTiles.columnsOf(wrong, "sound"), 1);
    }

    function test_writing_a_size_asks_the_settings_for_the_whole_list_with_the_other_tiles_as_they_are() {
        const layers = createTemporaryObject(layersComponent, this, { writableKeys: ["panelWide"], userText: '{"version":1,"density":"compact","panelWide":["network","sunset"]}' });
        const asked = [];
        layers.writeRequested.connect(text => asked.push(JSON.parse(text)));
        verify(PanelTiles.write(layers, "sound", 2));
        compare(asked[0].panelWide, ["network", "sunset", "sound"]);
        compare(asked[0].density, "compact");
        layers.userText = JSON.stringify(asked[0]);
        verify(PanelTiles.write(layers, "network", 1));
        compare(asked[1].panelWide, ["sunset", "sound"]);
    }

    function test_writing_a_size_is_refused_where_the_settings_refuse() {
        ignoreWarning(/settings.json holds no JSON object/);
        ignoreWarning(/settings.json holds no JSON object/);
        const layers = createTemporaryObject(layersComponent, this, { writableKeys: ["panelWide"], userText: "{ broken" });
        verify(!PanelTiles.write(layers, "sound", 2));
    }

    function test_two_lists_are_the_same_when_they_make_the_same_areas_wide() {
        verify(PanelTiles.same([], []));
        verify(PanelTiles.same(["sound", "display"], ["display", "sound"]));
        verify(PanelTiles.same(["sunset"], null), "names of no area and no list count for nothing");
        verify(!PanelTiles.same(["sound"], []));
        verify(!PanelTiles.same(["sound"], ["display"]));
    }

    function test_unknown_names_in_the_list_make_nothing_wide_and_stay_in_it() {
        compare(PanelTiles.columnsOf(["sunset"], "sound"), 1);
        compare(PanelTiles.sized(["sunset"], "sound", 2), ["sunset", "sound"]);
    }

    function test_making_a_tile_wide_adds_it_once_and_small_takes_it_out() {
        compare(PanelTiles.sized([], "display", 2), ["display"]);
        compare(PanelTiles.sized(["display"], "display", 2), ["display"]);
        compare(PanelTiles.sized(["sound", "display"], "sound", 1), ["display"]);
        compare(PanelTiles.sized([], "display", 1), []);
        compare(PanelTiles.sized("junk", "display", 2), ["display"]);
    }
}
