// Pure keyboard-to-action rules shared by every review surface (panel, diff, file, history). No
// Herdr imports, so this is testable in Node. Each view owns its own on_key_down and `props()`
// derived context, and asks reviewAction what (if anything) the keystroke means right now.
//
// context: { surface: "panel" | "diff" | "file" | "history", typing, canEdit, canStage,
//   canUnstage, canOpen, canHistory, historyMode }. All booleans default to falsy/enabled as
// noted below when absent, so a caller only needs to set what applies to it.
//
// Returns one of "previous", "next", "edit", "history", "zoom", "stage", "unstage", "open", "back", "send-comments", or
// null when the keystroke means nothing here (unhandled keys, modified chords and text input all
// fall through to null so the view's own handling, or the browser default, still runs).
// The modifiers an event carries. Real key events name them in `keystroke` ("shift-enter", "cmd-f") even where the
// `modifiers` flags are empty or incomplete, so read both: Shift+Enter must never be mistaken for a plain Enter.
function modifiersOf(e) {
  const m = (e && e.modifiers) || {};
  const parts = e && typeof e.keystroke === "string" ? e.keystroke.split("-").slice(0, -1) : [];
  const has = (...names) => names.some((name) => parts.includes(name));
  return {
    platform: Boolean(m.platform) || has("cmd", "platform", "super"),
    control: Boolean(m.control) || has("ctrl", "control"),
    alt: Boolean(m.alt) || has("alt", "option"),
    shift: Boolean(m.shift) || has("shift"),
  };
}
function isModified(e) {
  const m = modifiersOf(e);
  return m.platform || m.control || m.alt || m.shift;
}

const SURFACES = new Set(["panel", "diff", "file", "history"]);

export function reviewAction(event, context = {}) {
  if (!event || context.typing) return null;
  const key = event.key;
  const surface = context.surface;
  if (!SURFACES.has(surface)) return null;
  // Shift+Enter sends every unsent saved comment to the agent (Enter alone saved the comment and closed its card).
  // Only on the working-tree views, and only when the caller says there is something to send.
  const m = modifiersOf(event);
  if (key === "enter" && m.shift && !m.platform && !m.control && !m.alt) return surface !== "history" && context.canSendComments ? "send-comments" : null;
  if (isModified(event)) return null;

  if (surface === "history") {
    if (key === "l" || key === "escape") return "back";
    if (key === "enter") return context.canOpen ? "open" : null;
    if (key === "j" || key === "down") return "next";
    if (key === "k" || key === "up") return "previous";
    return null;
  }

  // Working-tree surfaces (panel, diff, file): Enter opens the selection in the editor, and `l`
  // opens history, unless the caller says history does not apply here right now.
  if (key === "enter") return context.canEdit ? "edit" : null;
  if (key === "l") return context.canHistory === false ? null : "history";
  // `z` zooms the diff pane (pane mode), the keyboard twin of the pane header's zoom button and cmd-shift-enter.
  if (key === "z") return context.canZoom ? "zoom" : null;

  if (surface === "panel") {
    if (key === "j" || key === "down") return "next";
    if (key === "k" || key === "up") return "previous";
    if (key === "s") return context.canStage ? "stage" : null;
    if (key === "u") return context.canUnstage ? "unstage" : null;
  }

  return null;
}
