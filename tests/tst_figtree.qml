pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta

TestCase {
    id: testCase

    name: "Figtree"
    visible: true
    when: windowShown
    width: 800
    height: 600

    Component {
        id: sample

        Text {
            property int weightName: Font.Normal

            text: "Hamburgefonstiv 0123456789"
            font.family: "Figtree"
            font.features: Typeface.features
            font.pixelSize: 40
            font.weight: weightName
        }
    }

    function widthAt(weight: int): real {
        const item = createTemporaryObject(sample, testCase, {
            weightName: weight
        });
        return item.contentWidth;
    }

    function test_the_font_file_is_found_as_the_family_Figtree() {
        verify(Qt.fontFamilies().indexOf("Figtree") >= 0);
    }

    function test_the_four_weights_of_rekta_set_four_different_widths() {
        const widths = [Font.Light, Font.Normal, Font.Medium, Font.DemiBold].map(weight => widthAt(weight));
        for (let i = 1; i < widths.length; i++)
            verify(widths[i] > widths[i - 1], "weight step " + i + " is not wider: " + widths.join(", "));
    }
}
