import QtQuick
import QtTest
import Settings

TestCase {
    id: testCase

    name: "TilingLayer"

    readonly property var wide: ({ name: "WIDE", width: 1920, height: 1080 })
    readonly property var tall: ({ name: "TALL", width: 1080, height: 1920 })
    readonly property var gaps: ({ narrow: 3, wide: 7 })

    Component {
        id: layersComponent

        Layers {}
    }

    function settings(user: var, preset: var): var {
        return createTemporaryObject(layersComponent, testCase, { userText: JSON.stringify(user ?? {}), defaultsText: JSON.stringify(preset ?? {}) });
    }

    function lines(screens: var, user: var, preset: var): var {
        return TilingLayer.textOf(screens, TilingLayer.choicesOf(settings(user, preset)), gaps).split("\n").filter(line => line !== "" && !line.startsWith("#"));
    }

    function layoutLine(user: var, preset: var): string {
        return lines([wide, tall], user, preset).find(line => line.startsWith("screenDefaultLayout"));
    }

    function test_without_a_choice_each_format_has_its_arrangement_and_nothing_is_locked_or_switched() {
        compare(lines([wide, tall]), ["[Plugins]", "[Script-krohnkite]", "screenDefaultLayout=TALL:stacked,:tile", "screenGapBetween=0", "screenGapLeft=0", "screenGapRight=0", "screenGapTop=0", "screenGapBottom=0"]);
    }

    function test_the_file_says_first_who_writes_it_and_where_to_choose() {
        const text = TilingLayer.textOf([wide], TilingLayer.choicesOf(settings()), gaps);
        verify(text.startsWith("# Written by rekta-shell"));
        verify(text.includes("~/.config/rekta-shell/settings.json"));
    }

    function test_every_arrangement_a_person_chose_is_locked_and_changes_its_own_format_alone_data() {
        return [
            { tag: "left", user: { tilingWide: "left" }, line: "TALL:stacked,:tile" },
            { tag: "columns", user: { tilingWide: "columns" }, line: "TALL:stacked,:columns" },
            { tag: "wide free", user: { tilingWide: "free" }, line: "TALL:stacked,:floating" },
            { tag: "top", user: { tilingTall: "top" }, line: "TALL:stacked,:tile" },
            { tag: "halves", user: { tilingTall: "halves" }, line: "TALL:binarytree,:tile" },
            { tag: "tall free", user: { tilingTall: "free" }, line: "TALL:floating,:tile" }
        ];
    }

    function test_every_arrangement_a_person_chose_is_locked_and_changes_its_own_format_alone(data) {
        compare(layoutLine(data.user), `screenDefaultLayout[$i]=${data.line}`);
        compare(layoutLine({}, data.user), `screenDefaultLayout=${data.line}`, "as a preset it stays open");
    }

    function test_a_gap_goes_on_all_five_sides_locked_only_when_chosen_data() {
        return [
            { tag: "none", px: 0 },
            { tag: "narrow", px: 3 },
            { tag: "wide", px: 7 }
        ];
    }

    function test_a_gap_goes_on_all_five_sides_locked_only_when_chosen(data) {
        const sides = ["Between", "Left", "Right", "Top", "Bottom"];
        compare(lines([wide], { tilingGap: data.tag }).slice(-5), sides.map(side => `screenGap${side}[$i]=${data.px}`));
        compare(lines([wide], {}, { tilingGap: data.tag }).slice(-5), sides.map(side => `screenGap${side}=${data.px}`));
    }

    function test_on_and_off_switch_the_script_and_system_says_nothing() {
        compare(lines([wide], { tiling: "on" })[1], "krohnkiteEnabled[$i]=true");
        compare(lines([wide], { tiling: "off" })[1], "krohnkiteEnabled[$i]=false");
        compare(lines([wide], {}, { tiling: "off" })[1], "krohnkiteEnabled=false");
        verify(!lines([wide], { tiling: "system" }).some(line => line.startsWith("krohnkiteEnabled")));
    }

    function test_the_persons_choice_wins_over_the_preset() {
        compare(layoutLine({ tilingWide: "left" }, { tilingWide: "columns", tilingTall: "halves" }), "screenDefaultLayout[$i]=TALL:binarytree,:tile");
    }

    function test_an_unknown_value_counts_as_not_set_and_is_named_with_the_valid_ones() {
        const wrong = settings({ tilingWide: "diagonal", tilingGap: 4 }, { tilingWide: "columns" });
        compare(TilingLayer.choiceOf(wrong, "tilingWide"), { value: "columns", chosen: false });
        compare(TilingLayer.choiceOf(wrong, "tilingGap"), { value: "none", chosen: false });
        compare(TilingLayer.faultsOf(wrong), ["tilingWide is \"diagonal\", not one of left, columns, free; it counts as not set", "tilingGap is 4, not one of none, narrow, wide; it counts as not set"]);
        compare(TilingLayer.faultsOf(settings({}, { tilingTall: "rows" })).length, 1, "in a preset too");
        compare(TilingLayer.faultsOf(settings({ tilingTall: "halves" })), []);
    }

    function test_the_shells_own_values_are_the_first_of_each_setting() {
        const layers = settings();
        for (const [key, words] of Object.entries(TilingLayer.values))
            compare(layers.builtIn[key], words[0], key);
    }

    function test_a_screen_higher_than_wide_is_tall_and_a_square_one_is_not() {
        compare(TilingLayer.settingOf(tall), "tilingTall");
        compare(TilingLayer.settingOf(wide), "tilingWide");
        compare(TilingLayer.settingOf({ width: 1000, height: 1000 }), "tilingWide");
    }

    function test_the_shortcut_goes_to_the_other_arrangement_and_back_and_nowhere_from_free() {
        compare(TilingLayer.otherOf("tilingWide", "left"), "columns");
        compare(TilingLayer.otherOf("tilingWide", "columns"), "left");
        compare(TilingLayer.otherOf("tilingTall", "top"), "halves");
        compare(TilingLayer.otherOf("tilingTall", "halves"), "top");
        compare(TilingLayer.otherOf("tilingWide", "free"), "");
        compare(TilingLayer.otherOf("tilingTall", "free"), "");
    }

    function same(before: var, after: var, user: var): bool {
        const first = TilingLayer.textOf(before, TilingLayer.choicesOf(settings()), gaps);
        return TilingLayer.same(first, TilingLayer.textOf(after, TilingLayer.choicesOf(settings(user)), gaps), after);
    }

    function test_only_what_changes_for_a_screen_that_is_there_makes_another_file() {
        const turned = { name: "WIDE", width: 1080, height: 1920 };
        verify(same([wide, tall], [wide, tall]));
        verify(same([wide, tall], [wide]), "the tall one unplugged");
        verify(same([wide, tall], [tall]), "the wide one unplugged");
        verify(same([tall], [tall, wide]), "a wide one new");
        verify(!same([wide], [wide, tall]), "a tall one new");
        verify(!same([wide, tall], [turned, tall]), "turned to tall");
        verify(!same([turned, tall], [wide, tall]), "turned to wide");
        verify(!same([wide], [wide], { tilingWide: "columns" }));
        verify(!same([wide], [wide], { tilingWide: "left" }), "the same arrangement, now locked");
        verify(!same([wide], [wide], { tilingGap: "wide" }));
        verify(!same([wide], [wide], { tiling: "off" }));
    }

    function test_a_name_with_other_characters_stays_out_of_the_file_data() {
        return [
            { tag: "line break", name: "X\n[Plugins]\nkrohnkiteEnabled=false" },
            { tag: "comma", name: "X,Y" },
            { tag: "colon", name: "X:Y" },
            { tag: "no name", name: "" }
        ];
    }

    function test_a_name_with_other_characters_stays_out_of_the_file(data) {
        const odd = { name: data.name, width: 1080, height: 1920 };
        compare(lines([odd, tall]), lines([tall]));
    }

    function test_the_names_outputs_have_stand_in_the_file() {
        for (const name of ["OUT-1", "OUT-A-1", "Virtual-out_1.a"])
            verify(lines([{ name, width: 1080, height: 1920 }]).includes(`screenDefaultLayout=${name}:stacked,:tile`), name);
    }

    function test_no_file_yet_is_never_the_same() {
        verify(!TilingLayer.same("", TilingLayer.textOf([wide], TilingLayer.choicesOf(settings()), gaps), [wide]));
    }

    // What the settings app reads from a kwinrc that is not ours

    function found(text: string): var {
        return TilingLayer.foundIn((key, group) => Kconfig.valueIn(text, group, key));
    }

    function test_a_kwinrc_says_whether_windows_tile_how_and_whether_with_a_gap() {
        const own = found("[Plugins]\nkrohnkiteEnabled[$i]=true\n[Script-krohnkite]\nscreenDefaultLayout=:spiral\nscreenGapTop=0\n");
        compare(own.enabled, "true");
        compare(own.layouts, ":spiral");
        verify(own.gap);
    }

    function test_a_kwinrc_without_tiling_says_nothing() {
        const own = found("[Plugins]\nblurEnabled=true\n[Windows]\nscreenGapTop=4\n");
        compare(own.enabled, undefined);
        compare(own.layouts, undefined);
        verify(!own.gap);
    }

    function test_every_name_and_number_the_script_knows_counts_as_known_data() {
        const names = ["tile", "monocle", "threecolumn", "spiral", "quarter", "stacked", "columns", "spread", "floating", "stair", "binarytree", "cascade"];
        return names.map((name, number) => ({ tag: name, number: number }));
    }

    function test_every_name_and_number_the_script_knows_counts_as_known(data) {
        const spellings = [data.tag, data.tag.toUpperCase(), `${data.tag}Layout`, `${data.number}`];
        compare(TilingLayer.unknownLayouts(spellings.map(name => `:${name}`).join(",")), []);
        for (const name of spellings)
            compare(TilingLayer.knownLayout(name), data.tag, name);
    }

    function test_an_unknown_name_is_told_with_the_layout_that_holds_instead_data() {
        return [
            { tag: "alone", line: ":btree", name: "btree", instead: "tile" },
            { tag: "a number too high", line: ":12", name: "12", instead: "tile" },
            { tag: "before one for every screen", line: "TALL:btree, :columns", name: "btree", instead: "columns" },
            { tag: "beside another screen's", line: "WIDE:columns,TALL:btree", name: "btree", instead: "tile" },
            { tag: "beside one for a single desktop", line: "TALL:btree,TALL:work:columns", name: "btree", instead: "tile" },
            { tag: "for a desktop and an activity", line: "TALL:home:work:btree", name: "btree", instead: "tile" }
        ];
    }

    function test_an_unknown_name_is_told_with_the_layout_that_holds_instead(data) {
        compare(TilingLayer.unknownLayouts(data.line), [{ name: data.name, instead: data.instead }]);
    }

    function test_an_entry_without_a_layout_is_no_unknown_name() {
        compare(TilingLayer.unknownLayouts("columns,,a:b:c:d:e"), []);
    }

    function test_a_layout_there_is_a_word_for_leads_back_to_its_value() {
        compare(TilingLayer.valueOf("binarytree"), "halves");
        compare(TilingLayer.valueOf("spiral"), undefined);
    }

    function test_what_a_line_of_layouts_gives_every_screen_it_does_not_name_data() {
        return [
            { tag: "after a named screen", line: "TALL:stacked,:columns", value: "columns" },
            { tag: "only a named screen", line: "TALL:columns", value: "left" },
            { tag: "one for a single desktop", line: ":work:columns,:binarytree", value: "halves" },
            { tag: "a name it does not know", line: ":btree", value: "left" },
            { tag: "a layout without a word", line: ":spiral", value: "" }
        ];
    }

    function test_what_a_line_of_layouts_gives_every_screen_it_does_not_name(data) {
        compare(TilingLayer.generalValue(data.line), data.value);
    }
}
