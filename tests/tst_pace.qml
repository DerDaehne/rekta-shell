pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import RektaShell.Pace

// Offscreen a window draws about every 10 ms if it is asked to, so animations that follow its frames step nearly each time that
// soon. Those that follow Qt's own timer, which ticks every 16 ms, take every second step later.
TestCase {
    id: testCase

    name: "Pace"
    when: windowShown
    width: 200
    height: 100
    visible: true

    property var steps: []

    PaceByFrames {}

    Rectangle {
        id: box

        width: 20
        height: 20
        color: "black"
        onXChanged: testCase.steps.push(Date.now())
    }

    NumberAnimation {
        id: move

        target: box
        property: "x"
        from: 0
        to: 150
        duration: 600
    }

    QtObject {
        id: unseen

        property real value: 0
    }

    SequentialAnimation {
        id: unseenMove

        PauseAnimation {
            duration: 100
        }
        NumberAnimation {
            target: unseen
            property: "value"
            from: 0
            to: 1
            duration: 200
        }
    }

    function test_an_animation_steps_with_the_frames_of_the_window_it_moves() {
        steps = [];
        const begun = Date.now();
        move.start();
        tryCompare(move, "running", false);
        verify(Date.now() - begun >= 550, "it takes its duration, however many frames it gets");
        compare(box.x, 150);
        const soon = steps.filter((time, i) => i > 0 && time - steps[i - 1] <= 12);
        verify(soon.length > steps.length / 2, `${soon.length} of ${steps.length} steps came sooner than Qt's timer ticks`);
    }

    function test_an_animation_that_draws_nothing_runs_to_its_end() {
        unseenMove.start();
        tryCompare(unseenMove, "running", false);
        compare(unseen.value, 1);
    }
}
