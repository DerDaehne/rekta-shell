.pragma library

// The value of a key in the text of a KConfig file, also with flags such as [$i] behind the group or the key; the last one
// counts, up to one marked [$i], as KConfig reads it. undefined where the file does not set it.
function valueIn(text, group, key) {
    let inGroup = false;
    let value;
    let locked = false;
    for (const rawLine of text.split("\n")) {
        const line = rawLine.trim();
        const equals = line.indexOf("=");
        if (line.startsWith("["))
            inGroup = withoutFlags(line) === `[${group}]`;
        else if (!locked && inGroup && equals > 0 && withoutFlags(line.slice(0, equals)) === key) {
            value = line.slice(equals + 1).trim();
            locked = isImmutable(line.slice(0, equals));
        }
    }
    return value;
}

function isImmutable(name) {
    return /\[\$[a-z]*i[a-z]*\]/.test(name);
}

function withoutFlags(name) {
    return name.replace(/\s*\[\$[^\]]*\]\s*$/, "").trim();
}

// Whether a value counts as true for KConfig.
function isTrue(value) {
    return ["true", "on", "yes", "1"].includes(value.toLowerCase());
}
