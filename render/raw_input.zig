pub const MouseButton = enum { left, right, middle };
pub const ButtonAction = enum { press, release };
pub const KeyAction = enum { press, release };

pub const ButtonEvent = struct {
    button: MouseButton,
    action: ButtonAction,
    pos: Vector2xy(f32),
    shift: bool,
    time: f64,
};

pub const MouseEvent = union(enum) {
    cursor_pos: Vector2xy(f32),
    button: ButtonEvent,
    scroll: i32,
};

pub const KeyEvent = struct {
    key: glfw.Key,
    action: KeyAction,
    shift: bool,
    control: bool,
    pos: Vector2xy(f32),
};

pub const KeyboardEvent = union(enum) {
    key: KeyEvent,
    char: u21,
};

pub const Queue = struct {
    mouse_events: std.Deque(MouseEvent) = .empty,
    keyboard_events: std.Deque(KeyboardEvent) = .empty,

    pub fn deinit(self: *@This(), gpa: std.mem.Allocator) void {
        self.mouse_events.deinit(gpa);
        self.keyboard_events.deinit(gpa);
    }

    pub fn clear(self: *@This()) void {
        self.mouse_events.head = 0;
        self.mouse_events.len = 0;
        self.keyboard_events.head = 0;
        self.keyboard_events.len = 0;
    }

    pub fn popMouseEvent(self: *@This()) ?MouseEvent {
        return self.mouse_events.popFront();
    }

    pub fn popKeyboardEvent(self: *@This()) ?KeyboardEvent {
        return self.keyboard_events.popFront();
    }

    pub fn queueCursorPos(self: *@This(), gpa: std.mem.Allocator, pos: Vector2xy(f32)) !void {
        try self.mouse_events.pushBack(gpa, .{ .cursor_pos = pos });
    }

    pub fn queueMouseButton(
        self: *@This(),
        gpa: std.mem.Allocator,
        button: MouseButton,
        action: ButtonAction,
        pos: Vector2xy(f32),
        shift: bool,
        time: f64,
    ) !void {
        try self.mouse_events.pushBack(gpa, .{ .button = .{
            .button = button,
            .action = action,
            .pos = pos,
            .shift = shift,
            .time = time,
        } });
    }

    pub fn queueScroll(self: *@This(), gpa: std.mem.Allocator, amount: i32) !void {
        try self.mouse_events.pushBack(gpa, .{ .scroll = amount });
    }

    pub fn queueKey(
        self: *@This(),
        gpa: std.mem.Allocator,
        key: glfw.Key,
        action: KeyAction,
        shift: bool,
        control: bool,
        pos: Vector2xy(f32),
    ) !void {
        try self.keyboard_events.pushBack(gpa, .{ .key = .{
            .key = key,
            .action = action,
            .shift = shift,
            .control = control,
            .pos = pos,
        } });
    }

    pub fn queueChar(self: *@This(), gpa: std.mem.Allocator, codepoint: u21) !void {
        try self.keyboard_events.pushBack(gpa, .{ .char = codepoint });
    }
};

const std = @import("std");

const glfw = @import("mach-glfw");
const main = @import("main");

const Vector2xy = main.Vector2xy;
