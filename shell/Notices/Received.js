.pragma library

// What a program may put into a notification. All of it is a stranger's: words are cut, names and paths beyond their
// length are left out, and anything of another type than expected counts as missing.

const longest = {
    name: 200,
    summary: 500,
    body: 5000,
    action: 100,
    // Cut, these would name something else. GTK writes what an action opens, a file's URL, into its identifier.
    identifier: 1024,
    path: 4096
};
const mostActions = 20;
// What the sounds and the system's own notices read, beside the hints that are fields of their own.
const keptHints = ["sound-name", "sound-file", "suppress-sound", "x-kde-appname", "x-kde-eventId"];
const imageData = ["image-data", "image_data", "icon_data"];

function words(value, length) {
    // A character of two code units is never cut in half.
    return typeof value === "string" ? value.slice(0, length).replace(/[\uD800-\uDBFF]$/, "") : "";
}

function whole(value, length) {
    return typeof value === "string" && value.length <= length ? value : "";
}

// Programs send flags as true, 1 or "true".
function flag(value) {
    return value === true || value === 1 || value === "true" || value === "1";
}

function urgency(value) {
    return [0, 1, 2].includes(value) ? value : 1;
}

// [identifier, text, identifier, text, …] as pairs; a list that does not pair up is none.
function actions(list) {
    if (list.length % 2 !== 0)
        return [];
    const pairs = [];
    for (let i = 0; i < list.length && pairs.length < mostActions; i += 2) {
        if (whole(list[i], longest.identifier) !== "")
            pairs.push([list[i], words(list[i + 1], longest.action)]);
    }
    return pairs;
}

// Each a word, a number or a flag.
function plainHints(hints) {
    const isPlain = value => ["boolean", "number"].includes(typeof value) || whole(value, longest.path) !== "";
    return keptHints.filter(key => isPlain(hints[key])).reduce((kept, key) => Object.assign(kept, { [key]: hints[key] }), {});
}

// The picture sent as pixels, which keepPicture turns into a path, else the one named by its path or icon name.
function image(hints, keepPicture) {
    const key = imageData.find(name => name in hints);
    return (key ? keepPicture(hints[key]) : "") || whole(hints["image-path"], longest.path) || whole(hints["image_path"], longest.path);
}

// The arguments of Notify as the fields of a Notice.
function fields(args, keepPicture) {
    const [appName, , appIcon, summary, body, actionList, hints, expireTimeout] = args;
    return {
        appName: words(appName, longest.name),
        appIcon: whole(appIcon, longest.path),
        summary: words(summary, longest.summary),
        body: words(body, longest.body),
        desktopEntry: whole(hints["desktop-entry"], longest.identifier),
        image: image(hints, keepPicture),
        urgency: urgency(hints.urgency),
        resident: flag(hints.resident),
        fleeting: flag(hints.transient),
        expireTimeout,
        actionPairs: actions(actionList),
        hints: plainHints(hints)
    };
}
