import QtQuick
import QtTest
import Settings

TestCase {
    name: "Kconfig"

    readonly property string text: "[Other]\nkey=other\n\n[Group][$i]\n# key=comment\nkey[$i] = first\nkeys=longer\nempty=\n[Group][Nested]\nkey=nested\n"

    function test_a_key_is_read_from_its_own_group_with_and_without_flags() {
        compare(Kconfig.valueIn(text, "Group", "key"), "first");
        compare(Kconfig.valueIn(text, "Other", "key"), "other");
    }

    function test_a_key_the_file_does_not_set_is_undefined_and_an_empty_one_is_empty() {
        compare(Kconfig.valueIn(text, "Group", "missing"), undefined);
        compare(Kconfig.valueIn("", "Group", "key"), undefined);
        compare(Kconfig.valueIn(text, "Group", "empty"), "");
    }

    function test_the_last_of_two_values_counts() {
        compare(Kconfig.valueIn("[Group]\nkey=1\nkey=2\n", "Group", "key"), "2");
    }

    function test_a_value_marked_immutable_is_not_replaced_by_a_later_one() {
        compare(Kconfig.valueIn("[Group]\nkey[$i]=1\nkey=2\n", "Group", "key"), "1");
        compare(Kconfig.valueIn("[Group]\nkey[$ei]=1\nkey=2\n", "Group", "key"), "1");
        compare(Kconfig.valueIn("[Group]\nkey[$e]=1\nkey=2\n", "Group", "key"), "2");
    }

    function test_true_is_every_word_kconfig_takes_for_it() {
        for (const word of ["true", "TRUE", "on", "yes", "1"])
            verify(Kconfig.isTrue(word), word);
        for (const word of ["false", "off", "0", ""])
            verify(!Kconfig.isTrue(word), word);
    }

    function test_the_animation_factor_is_kdes_or_1() {
        compare(Kdeglobals.animationFactor("[KDE]\nAnimationDurationFactor[$i]=0\n"), 0);
        compare(Kdeglobals.animationFactor("[General]\nAnimationDurationFactor=0\n"), 1);
    }
}
