import QtQuick
import QtTest
import Rekta
import "Glide.js" as Glide

TestCase {
    id: testCase

    name: "Passage"
    when: windowShown
    visible: true
    width: 100
    height: 100

    readonly property easingCurve landing: ({ type: Easing.Bezier, bezierCurve: Tokens.easeLanding })
    readonly property easingCurve easeOut: ({ type: Easing.Bezier, bezierCurve: Tokens.easeOut })
    property Passage way: null

    Component {
        id: passageComponent

        Passage {
            arriveTime: Tokens.durationLong
            leaveTime: Tokens.durationModerate
        }
    }
    Component {
        id: spyComponent

        SignalSpy {}
    }

    function init() {
        Prefs.motion = "on";
        way = createTemporaryObject(passageComponent, testCase, { entry: 0 });
    }

    function cleanup() {
        Prefs.motion = "system";
    }

    function spy(name: string): SignalSpy {
        return createTemporaryObject(spyComponent, testCase, { target: way, signalName: name });
    }

    // Holds the passage where a machine at any speed finds it.
    function standAt(entry: real) {
        way.halt();
        way.entry = entry;
    }

    function strayTo(end: int, duration: real): real {
        return Glide.strayOnWay(testCase, way, "entry", end === 1 ? way.arrive : way.leave, end, duration, end === 1 ? landing : easeOut);
    }

    function test_the_time_left_is_the_share_of_the_way_left_never_under_duration_press_or_over_the_whole_time_data() {
        return [
            { tag: "a whole way", time: 400, share: 1, left: 400 },
            { tag: "three quarters", time: 400, share: 0.75, left: 300 },
            { tag: "nearly there", time: 400, share: 0.1, left: 100 },
            { tag: "nothing left", time: 400, share: 0, left: 100 },
            { tag: "past the start", time: 400, share: 1.2, left: 400 },
            { tag: "a way shorter than duration-press", time: 60, share: 0.5, left: 60 },
            { tag: "no motion", time: 0, share: 1, left: 0 }
        ];
    }

    function test_the_time_left_is_the_share_of_the_way_left_never_under_duration_press_or_over_the_whole_time(data) {
        compare(Tokens.durationPress, 100, "premise");
        fuzzyCompare(TurnRound.timeFor(data.time, data.share), data.left, 1e-9);
    }

    function test_a_whole_way_arrives_on_ease_landing_and_leaves_on_ease_out_each_in_its_own_time() {
        const arriving = strayTo(1, Tokens.durationLong);
        verify(arriving < 0.03, `arriving strays ${arriving}`);
        const leaving = strayTo(0, Tokens.durationModerate);
        verify(leaving < 0.03, `leaving strays ${leaving}`);
    }

    function test_turned_round_it_goes_from_where_it_stands_in_the_share_of_the_time_left_data() {
        return [
            { tag: "back in from three tenths", from: 0.3, end: 1, duration: 0.7 * 600 },
            { tag: "back out from six tenths", from: 0.6, end: 0, duration: 0.6 * 400 },
            { tag: "back in, nearly there", from: 0.95, end: 1, duration: 100 },
            { tag: "back out, hardly begun", from: 0.1, end: 0, duration: 100 }
        ];
    }

    function test_turned_round_it_goes_from_where_it_stands_in_the_share_of_the_time_left(data) {
        if (data.end === 1)
            way.leave();
        else
            way.arrive();
        standAt(data.from);
        const stray = strayTo(data.end, data.duration);
        verify(stray < 0.03, `strays ${stray}`);
    }

    function test_it_says_which_way_it_goes_without_a_gap_as_it_turns_and_which_end_it_reached() {
        const arrived = spy("arrived");
        const gone = spy("gone");
        way.arrive();
        verify(way.arriving && !way.leaving);
        standAt(0.5);
        verify(!way.arriving && !way.leaving, "halted it goes nowhere");
        way.arrive();
        const seen = [];
        way.leavingChanged.connect(() => seen.push(way.leaving));
        way.leave();
        compare(seen, [true], "turned, it leaves without a moment at rest");
        tryCompare(gone, "count", 1);
        verify(!way.leaving);
        compare(arrived.count, 0, "the arrival it was turned from never ends");
        way.arrive();
        tryCompare(arrived, "count", 1);
        compare(gone.count, 1);
    }

    function test_under_reduced_motion_it_is_at_its_end_at_once() {
        Prefs.motion = "off";
        const gone = spy("gone");
        way.arrive();
        compare(way.entry, 1);
        way.leave();
        compare(way.entry, 0);
        compare(gone.count, 1);
    }
}
