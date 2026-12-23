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
    property var places: []
    // Holds every second frame up, as a busy machine would.
    property bool busy: false

    property int frames: 0

    PaceByFrames {}

    Connections {
        target: testCase.Window.window

        function onAfterAnimating() {
            testCase.frames++;
        }
    }

    function stepped() {
        const now = Date.now();
        steps.push(now);
        places.push(box.x);
        while (busy && steps.length % 2 === 0 && Date.now() - now < 7) {}
    }

    // Until the frame asked for just before is due, while the animation is still on its way to start.
    function holdUp() {
        const begun = Date.now();
        while (Date.now() - begun < 8) {}
    }

    function median(values: var): real {
        return [...values].sort((a, b) => a - b)[Math.floor(values.length / 2)];
    }

    Rectangle {
        id: box

        width: 20
        height: 20
        color: "black"
        onXChanged: testCase.stepped()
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
        property double changedAt: 0

        onValueChanged: changedAt = changedAt || Date.now()
    }

    NumberAnimation {
        id: unseenFade

        target: unseen
        property: "value"
        from: 0
        to: 1
        duration: 200
    }

    NumberAnimation {
        id: unseenLast

        target: unseen
        property: "value"
        from: 0
        to: 1
        duration: 400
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
        const took = Date.now() - begun;
        verify(took >= 550, `600 ms took ${took} ms`);
        compare(box.x, 150);
        const soon = steps.filter((time, i) => i > 0 && time - steps[i - 1] <= 12);
        verify(soon.length > steps.length / 2, `${soon.length} of ${steps.length} steps came sooner than Qt's timer ticks`);
    }

    function test_steps_stay_even_when_frames_begin_late() {
        steps = [];
        places = [];
        busy = true;
        move.start();
        tryCompare(move, "running", false);
        busy = false;
        const pixelsPerMs = 150 / move.duration;
        const passed = places.slice(1).map((x, i) => (x - places[i]) / pixelsPerMs);
        const apart = median(passed.slice(1).map((ms, i) => Math.abs(ms - passed[i])));
        verify(apart <= 1.5, `steps differ by ${apart.toFixed(1)} ms from one to the next: ${passed.map(ms => ms.toFixed(0))}`);
    }

    function test_an_animation_that_draws_nothing_takes_its_duration() {
        const begun = Date.now();
        unseenMove.start();
        tryCompare(unseenMove, "running", false);
        const took = Date.now() - begun;
        compare(unseen.value, 1);
        verify(took >= 290 && took < 400, `300 ms took ${took} ms`);
    }

    // Offscreen the frames come faster than the screen claims, so they leave the animations ahead of the clock.
    function test_an_animation_goes_on_once_the_window_draws_no_more() {
        unseen.value = 0;
        move.start();
        unseenLast.start();
        frames = 0;
        tryVerify(() => testCase.frames > 10);
        move.stop();
        tryCompare(unseenLast, "running", false, 2000);
        compare(unseen.value, 1);
    }

    function test_an_animation_takes_its_first_step_at_once_data() {
        return [
            { tag: "in a window at rest", frameDue: false },
            { tag: "with a frame of the window due at the same moment", frameDue: true }
        ];
    }

    function test_an_animation_takes_its_first_step_at_once(data) {
        const waited = [];
        for (let i = 0; i < 9; i++) {
            wait(50);
            unseen.value = 0;
            unseen.changedAt = 0;
            if (data.frameDue) {
                testCase.Window.window.requestUpdate();
                Qt.callLater(testCase.holdUp);
            }
            const begun = Date.now();
            unseenFade.start();
            tryVerify(() => unseen.changedAt > 0, 1000);
            waited.push(unseen.changedAt - begun - (data.frameDue ? 8 : 0));
            unseenFade.stop();
        }
        // Waiting looks after timers every 10 ms only.
        verify(median(waited) <= 15, `the first steps came after ${waited} ms`);
    }

    // The render thread tells with these two signals when it draws; offscreen nothing else sends them.
    function test_a_window_begins_no_frame_while_its_last_one_is_drawn() {
        frames = 0;
        move.start();
        tryVerify(() => testCase.frames > 2);
        testCase.Window.window.beforeFrameBegin();
        frames = 0;
        wait(100);
        const whileDrawing = frames;
        testCase.Window.window.afterFrameEnd();
        compare(whileDrawing, 0);
        tryVerify(() => testCase.frames > 3, 200, "the frame it was asked for meanwhile comes once the last one is drawn");
        move.stop();
    }
}
