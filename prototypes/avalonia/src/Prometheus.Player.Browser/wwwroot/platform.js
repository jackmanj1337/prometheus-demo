// What the player app needs from the browser. Page.cs is the other half.

// The browser's "standard" button numbers, and the bits of PadButtons.
const buttons = [[0, 1], [1, 2], [2, 4], [3, 8], [14, 16], [15, 32], [12, 64], [13, 128], [4, 256], [5, 512], [9, 1024]];
const further = (a, b) => Math.abs(b ?? 0) > Math.abs(a) ? b : a;

/** Every gamepad together: button bits, then left stick across, left stick down and right stick down. */
export function readPad() {
    // Buttons pressed for another window are not for this one.
    const pads = document.hasFocus() ? navigator.getGamepads?.().filter(pad => pad?.connected) ?? [] : [];
    if (pads.length === 0) return null;
    const state = [0, 0, 0, 0];
    for (const pad of pads) {
        for (const [number, bit] of buttons) if (pad.buttons[number]?.pressed) state[0] |= bit;
        [0, 1, 3].forEach((axis, i) => state[i + 1] = further(state[i + 1], pad.axes[axis]));
    }
    return state;
}

/** Give the person a file, and say where it went. */
export async function saveFile(name, text) {
    const file = new File([text], name, { type: "application/json" });
    // An app on an iPhone's home screen has no downloads list, but it can share to Files.
    if (navigator.standalone && navigator.canShare?.({ files: [file] })) {
        await navigator.share({ files: [file] });
        return `${name} where you chose`;
    }
    const link = document.createElement("a");
    link.href = URL.createObjectURL(file);
    link.download = name;
    link.click();
    setTimeout(() => URL.revokeObjectURL(link.href), 60_000);
    return `${name} to your downloads`;
}

const key = "prometheus-battle";

export const loadBattle = () => localStorage.getItem(key);

export function keepBattle(battle) {
    localStorage.setItem(key, battle);
    navigator.storage?.persist?.(); // Ask the browser not to clear it when space runs short.
}
