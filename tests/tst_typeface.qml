pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta

TestCase {
    id: testCase

    name: "Typeface"
    visible: true
    when: windowShown
    width: 800
    height: 600

    // Characters Figtree's ss02 redraws: the I with serifs and the l with a tail are wider than the plain strokes.
    readonly property string confusables: "IlIlIl"

    Component {
        id: sample

        Text {
            property var set

            text: testCase.confusables
            font.family: Tokens.fontSans
            font.pixelSize: 40
            font.features: set
        }
    }

    function widthWith(set: var, text: string): real {
        const item = createTemporaryObject(sample, testCase, {
            set: set,
            text: text
        });
        return item.contentWidth;
    }

    function test_the_typeface_has_the_set_ss02_as_the_shell_asks_for_it() {
        const plain = widthWith({
            "ss02": 0
        }, testCase.confusables);
        verify(plain > 0, "no width without the set: the typeface is missing");
        verify(widthWith(Typeface.features, testCase.confusables) !== plain, "ss02 does not change the confusable letters: Qt does not apply the set");
    }

    function test_the_features_name_ss02() {
        compare(Typeface.features.ss02, 1);
        verify(!("tnum" in Typeface.features));
    }

    function test_tabular_figures_keep_ss02() {
        compare(Typeface.tabular.ss02, 1);
        compare(Typeface.tabular.tnum, 1);
        compare(widthWith(Typeface.tabular, testCase.confusables), widthWith(Typeface.features, testCase.confusables));
    }

    function test_a_list_without_ss02_loses_it() {
        const without = widthWith({
            "tnum": 1
        }, testCase.confusables);
        verify(without !== widthWith(Typeface.tabular, testCase.confusables));
    }

    function test_tabular_figures_are_equally_wide_and_proportional_ones_are_not() {
        compare(widthWith(Typeface.tabular, "1111"), widthWith(Typeface.tabular, "8888"));
        verify(widthWith(Typeface.features, "1111") !== widthWith(Typeface.features, "8888"), "the figures are already equally wide: tnum proves nothing");
    }

    function test_every_text_role_draws_with_ss02() {
        const body = createTemporaryObject(bodyComponent, testCase);
        body.text = testCase.confusables;
        compare(body.contentWidth, widthWith(Typeface.features, testCase.confusables));
        compare(body.font.features.ss02, 1);
    }

    Component {
        id: bodyComponent

        Body {
            font.pixelSize: 40
        }
    }
}
