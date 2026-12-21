fn mapMouseButton(button: raw_input.MouseButton) World.Screen.MouseButton {
    return switch (button) {
        .left => .left,
        .right => .right,
        .middle => .middle,
    };
}

fn mapButtonAction(action: raw_input.ButtonAction) logical_input.ButtonAction {
    return switch (action) {
        .press => .press,
        .release => .release,
    };
}

fn mapKey(key: glfw.Key, screen_is_open: bool) ?logical_input.Key {
    return switch (key) {
        .escape => if (screen_is_open) .close_screen else .exit_application,
        .e => if (screen_is_open) .close_screen else .open_screen,
        .w => .move_forward,
        .a => .move_left,
        .s => .move_back,
        .d => .move_right,
        .space => .jump,
        .left_shift => .sneak,
        .left_control => .sprint,
        .q => .drop,
        .one => .hotbar_1,
        .two => .hotbar_2,
        .three => .hotbar_3,
        .four => .hotbar_4,
        .five => .hotbar_5,
        .six => .hotbar_6,
        .seven => .hotbar_7,
        .eight => .hotbar_8,
        .nine => .hotbar_9,
        .backspace => .delete_text,
        .up => .previous_sign_line,
        .down, .enter, .kp_enter => .next_sign_line,
        else => null,
    };
}

fn mapKeyAction(action: raw_input.KeyAction) logical_input.KeyAction {
    return switch (action) {
        .press => .press,
        .release => .release,
    };
}

fn pointerTarget(world: *const World, cursor_pos: Vector2xy(f32)) logical_input.PointerTarget {
    if (gui.hoveredSlot(world, cursor_pos)) |slot| return .{ .slot = slot };
    if (gui.isInsideBackground(world, cursor_pos)) return .background;
    return .outside;
}

pub fn handleTickInput(event: main.Events.TickInput, queue: *raw_input.Queue) !void {
    const game = event.game;

    while (queue.popMouseEvent()) |raw| {
        switch (raw) {
            .cursor_pos => |cursor_pos| {
                if (game.world.screen != .container) continue;
                const target = pointerTarget(&game.world, cursor_pos);
                try game.handleHoverSlot(event.io, event.gpa, target);
            },
            .button => |button| {
                if (game.world.screen == .sign_editor) continue;
                if (game.world.screen == .container) {
                    if (button.action == .press and button.button == .left and
                        game.world.menu == .other and game.world.menu.other.kind == .enchanting_table)
                    {
                        if (gui.enchantButtonAt(button.pos)) |button_id| {
                            try game.handleClickButton(event.io, button_id);
                            continue;
                        }
                    }
                    const target = pointerTarget(&game.world, button.pos);
                    try game.handleClickSlot(event.io, event.gpa, .{
                        .target = target,
                        .button = mapMouseButton(button.button),
                        .action = mapButtonAction(button.action),
                        .shift = button.shift,
                        .time = button.time,
                    });
                } else {
                    switch (button.button) {
                        .left => game.handleAttack(button.action == .press),
                        .right => game.handleUse(button.action == .press),
                        .middle => {},
                    }
                }
            },
            .scroll => |amount| {
                game.handleHotbarScroll(amount);
            },
        }
    }

    while (queue.popKeyboardEvent()) |raw| {
        switch (raw) {
            .key => |key| {
                const screen_is_open = game.world.screen != .none;
                const mapped_key = mapKey(key.key, screen_is_open) orelse continue;
                var logical: logical_input.KeyEvent = .{
                    .key = mapped_key,
                    .action = mapKeyAction(key.action),
                    .shift = key.shift,
                    .control = key.control,
                };
                if (game.world.screen == .container) {
                    logical.hovered_slot = gui.hoveredSlot(&game.world, key.pos);
                }
                try game.handleKey(event.io, event.gpa, logical);
            },
            .char => |codepoint| {
                try game.handleTextInput(event.io, event.gpa, codepoint);
            },
        }
    }
}

const glfw = @import("mach-glfw");
const main = @import("main");

const gui = @import("gui.zig");
const raw_input = @import("raw_input.zig");

const Vector2xy = main.Vector2xy;
const World = main.World;
const logical_input = main.logical_input;
