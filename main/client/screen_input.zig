fn clickAction(io: std.Io, allocator: std.mem.Allocator, game: *Game, action: Menu.Action) !void {
    try interactions.click(io, allocator, game, game.world.getMenuPtr(), action);
}

fn clickCount(button: World.Screen.MouseButton) @FieldType(Menu.Action.Click, "count") {
    return switch (button) {
        .right => .one_or_half,
        else => .all,
    };
}

fn actionForTarget(
    target: logical_input.PointerTarget,
    button: World.Screen.MouseButton,
    shift: bool,
) ?Menu.Action {
    return switch (target) {
        .slot => |slot| if (button == .middle)
            .{ .clone = .{ .slot_index = slot } }
        else if (shift)
            .{ .quick_move = .{ .slot_index = slot } }
        else
            .{ .click = .{ .maybe_slot_index = slot, .count = clickCount(button) } },
        .background => null,
        .outside => .{ .click = .{ .maybe_slot_index = null, .count = clickCount(button) } },
    };
}

pub fn handleContainerMouseButton(
    io: std.Io,
    allocator: std.mem.Allocator,
    game: *Game,
    event: logical_input.ScreenMouseButton,
) !void {
    if (game.world.screen != .container) return;

    const gesture = &game.world.screen.container.gesture;
    if (event.action == .press) {
        if (game.world.maybe_cursor_stack != null) {
            gesture.drag_mode = switch (event.button) {
                .left => .split,
                .right => .single,
                .middle => .duplicate,
            };
            gesture.drag_button = event.button;
            try clickAction(io, allocator, game, .{ .drag = .{ .begin = gesture.drag_mode.? } });
        } else {
            const clicked: ?usize = switch (event.target) {
                .slot => |slot| @backingInt(slot),
                else => null,
            };
            const is_double = clicked != null and
                clicked.? == (gesture.last_click_slot orelse std.math.maxInt(usize)) and
                event.button == gesture.last_click_button and
                event.time - gesture.last_click_time < 0.250;
            gesture.swallow_release = true;
            gesture.pending_collect = if (is_double) clicked else null;
            gesture.last_click_slot = clicked;
            gesture.last_click_button = event.button;
            gesture.last_click_time = event.time;
            if (!is_double) {
                if (actionForTarget(event.target, event.button, event.shift)) |action|
                    try clickAction(io, allocator, game, action);
            }
        }
    } else {
        if (gesture.swallow_release) {
            gesture.swallow_release = false;
            if (gesture.pending_collect) |slot| {
                try clickAction(io, allocator, game, .{ .collect = .{ .slot_index = @fromBackingInt(@intCast(slot)) } });
                gesture.pending_collect = null;
            }
            return;
        }
        if (gesture.drag_mode) |_| {
            if (event.button != gesture.drag_button) {
                gesture.drag_mode = null;
                return;
            }
            if (event.target == .slot) {
                try clickAction(io, allocator, game, .{ .drag = .{ .add_slot = event.target.slot } });
            }
            if (event.target == .outside) {
                // Dropping outside the GUI throws the held stack.
                try clickAction(io, allocator, game, .{ .click = .{
                    .maybe_slot_index = null,
                    .count = if (event.button == .left) .all else .one_or_half,
                } });
            } else {
                try clickAction(io, allocator, game, .{ .drag = .finish });
            }
            gesture.drag_mode = null;
            return;
        }
        if (game.world.maybe_cursor_stack != null) {
            if (actionForTarget(event.target, event.button, event.shift)) |action|
                try clickAction(io, allocator, game, action);
        }
    }
}

pub fn handleContainerCursorPos(
    io: std.Io,
    allocator: std.mem.Allocator,
    game: *Game,
    target: logical_input.PointerTarget,
) !void {
    if (game.world.screen != .container) return;
    if (game.world.screen.container.gesture.drag_mode != null) {
        if (target == .slot) {
            try clickAction(io, allocator, game, .{ .drag = .{ .add_slot = target.slot } });
        }
    }
}

pub fn handleEnchantButton(io: std.Io, game: *Game, button_id: i8) !void {
    if (game.world.screen != .container) return;
    if (button_id >= 0) {
        const menu = game.world.getMenu();
        if (menu.canClickEnchantButton(&game.world.player, @intCast(button_id))) {
            try interactions.clickMenuButton(io, game, menu.network_id, button_id);
        }
    }
}

pub fn handleContainerHotbarKey(
    io: std.Io,
    allocator: std.mem.Allocator,
    game: *Game,
    hotkey: u4,
    hovered_slot: ?Menu.SlotIndex,
) !void {
    if (game.world.screen != .container) return;
    const slot = hovered_slot orelse return;
    if (game.world.maybe_cursor_stack != null) return;
    try clickAction(io, allocator, game, .{ .hotbar_swap = .{ .slot_index = slot, .hotbar_slot = hotkey } });
}

pub fn handleContainerDropKey(
    io: std.Io,
    allocator: std.mem.Allocator,
    game: *Game,
    hovered_slot: ?Menu.SlotIndex,
    all: bool,
) !void {
    if (game.world.screen != .container) return;
    const slot = hovered_slot orelse return;
    try clickAction(io, allocator, game, .{ .throw = .{ .slot_index = slot, .count = if (all) .all else .one } });
}

pub fn handleTextBackspace(io: std.Io, allocator: std.mem.Allocator, game: *Game) !void {
    switch (game.world.screen) {
        .none => {},
        .sign_editor => {
            const editor = &game.world.screen.sign_editor;
            const len = &editor.lens[editor.line];
            if (len.* > 0) len.* -= 1;
        },
        .container => if (game.world.menu == .other and game.world.menu.other.kind == .anvil) {
            const text = &game.world.screen.container.anvil_text;
            if (text.len > 0) {
                var start = text.len - 1;
                while (start > 0 and (text.buf[start] & 0xC0) == 0x80) start -= 1;
                const codepoint = std.unicode.utf8Decode(text.buf[start..text.len]) catch 0;
                text.units -|= if (codepoint > 0xFFFF) 2 else 1;
                text.len = start;
                try interactions.sendAnvilName(io, allocator, game, text.buf[0..text.len]);
            }
        },
    }
}

pub fn handleChar(io: std.Io, allocator: std.mem.Allocator, game: *Game, codepoint: u21) !void {
    switch (game.world.screen) {
        .none => {},
        .sign_editor => {
            const editor = &game.world.screen.sign_editor;
            var utf8: [4]u8 = undefined;
            const n = std.unicode.utf8Encode(codepoint, &utf8) catch return;
            const line = &editor.lines[editor.line];
            const len = &editor.lens[editor.line];
            if (len.* + n > line.len) return;
            @memcpy(line[len.*..][0..n], utf8[0..n]);
            len.* += n;
        },
        .container => if (game.world.menu == .other and game.world.menu.other.kind == .anvil) {
            const text = &game.world.screen.container.anvil_text;
            var utf8: [4]u8 = undefined;
            const n = std.unicode.utf8Encode(codepoint, &utf8) catch return;
            const units: usize = if (codepoint > 0xFFFF) 2 else 1; // Java UTF-16 length
            if (text.units + units > 30) return;
            @memcpy(text.buf[text.len..][0..n], utf8[0..n]);
            text.len += n;
            text.units += units;
            try interactions.sendAnvilName(io, allocator, game, text.buf[0..text.len]);
        },
    }
}

pub fn handleSignRow(game: *Game, delta: i8) void {
    if (game.world.screen == .sign_editor) {
        const editor = &game.world.screen.sign_editor;
        editor.line = @intCast(@mod(@as(i32, @intCast(editor.line)) + delta, 4));
    }
}

const std = @import("std");

const main = @import("main");

const interactions = @import("interactions.zig");
const logical_input = @import("logical_input.zig");

const Game = main.Client.Game;
const Menu = main.Menu;
const World = main.World;
