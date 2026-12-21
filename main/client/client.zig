pub const Client = union(enum) {
    idle: Idle,
    connecting: Connecting,
    game: Game,

    pub const Idle = struct {
        gpa: std.mem.Allocator,

        pub fn initConnection(
            self: *@This(),
            io: std.Io,
            allocator: std.mem.Allocator,
            address: []const u8,
            port: u16,
            session: Session,
        ) !void {
            const gpa = self.gpa;

            const connection_handle: Connection.Handle = try .init(io, allocator, address, port, session);

            const client: *Client = @alignCast(@fieldParentPtr("idle", self));

            client.* = .{ .connecting = .{
                .gpa = gpa,

                .connection_handle = connection_handle,
            } };
        }
    };
    pub const Connecting = struct {
        gpa: std.mem.Allocator,

        connection_handle: Connection.Handle,
    };
    pub const Game = struct {
        gpa: std.mem.Allocator,

        connection_handle: Connection.Handle,

        world: World,
        partial_tick: f64 = 0,
        tick_delay: f64 = 0,
        input_manager: InputManager = .{},

        pub fn handleRotate(self: *@This(), rotation: Vector2xy(i32)) void {
            const player = &self.world.player;

            player.base.rotation.yaw -= @as(f32, @floatFromInt(rotation.x)) / 5;
            player.base.rotation.pitch -= @as(f32, @floatFromInt(rotation.y)) / 5;

            player.base.rotation.pitch = @max(@min(90, player.base.rotation.pitch), -90);
        }

        pub fn handleInputOnTick(self: *@This(), io: std.Io, allocator: std.mem.Allocator) !void {
            const interactions = @import("interactions.zig");

            const player = &self.world.player;
            const inputs = &self.input_manager;

            try interactions.updateHotbarSlot(io, self, player);

            // If a menu was open at the start:
            // No hand inputs or movements this tick
            // Attack cooldown = 10000

            // Note that it is possible to *open* the inventory
            // and perform another action on the same tick
            const screen_was_open = self.world.screen != .none;

            inputs.cooldown.attack -|= 1;
            inputs.cooldown.auto_use -|= 1;
            inputs.pending = .{};

            // Let the UI layer translate buffered raw window input into
            // logical game/screen events against the current state.
            try main.Events.dispatch(main.Events.TickInput, .{
                .game = self,
                .io = io,
                .gpa = allocator,
            });

            if (screen_was_open) {
                inputs.pending = .{};
                inputs.hand = .{};
                inputs.movement = .{};
                inputs.cooldown.attack = 10000;
            }

            for (0..inputs.pending.drop) |_| if (inputs.movement.sprint) try interactions.dropEntireStack(io, self) else try interactions.dropSingleItem(io, self);

            if (player.item_in_use != null) {
                if (!inputs.hand.use) try interactions.stopUsingItem(io, self, player);
            } else {
                for (0..inputs.pending.attack) |_| try interactions.attack(io, self, player);
                for (0..inputs.pending.use) |_| try interactions.use(io, self, player);
                for (0..inputs.pending.pick) |_| try interactions.pick(io, self, player);
            }
            if (inputs.hand.use and self.input_manager.cooldown.auto_use == 0 and player.item_in_use == null) {
                try interactions.use(io, self, player);
            }

            if (!inputs.hand.attack) self.input_manager.cooldown.attack = 0;

            if (self.input_manager.cooldown.attack == 0 and player.item_in_use == null) {
                if (inputs.hand.attack and self.world.crosshair == .block)
                    try interactions.updateBlockMining(io, self, player, self.world.crosshair.block.pos, self.world.crosshair.block.face)
                else
                    try interactions.stopMiningBlock(io, self);
            }
        }

        pub fn handleHoverSlot(
            self: *@This(),
            io: std.Io,
            allocator: std.mem.Allocator,
            target: logical_input.PointerTarget,
        ) !void {
            const screen_input = @import("screen_input.zig");
            if (self.world.screen == .container) {
                try screen_input.handleContainerCursorPos(io, allocator, self, target);
            }
        }

        pub fn handleClickSlot(
            self: *@This(),
            io: std.Io,
            allocator: std.mem.Allocator,
            event: logical_input.ScreenMouseButton,
        ) !void {
            const screen_input = @import("screen_input.zig");
            if (self.world.screen == .container) {
                try screen_input.handleContainerMouseButton(io, allocator, self, event);
            }
        }

        pub fn handleClickButton(self: *@This(), io: std.Io, button_id: i8) !void {
            const screen_input = @import("screen_input.zig");
            try screen_input.handleEnchantButton(io, self, button_id);
        }

        pub fn handleAttack(self: *@This(), pressed: bool) void {
            const inputs = &self.input_manager;
            if (pressed) {
                inputs.pending.attack += 1;
                inputs.hand.attack = true;
            } else {
                inputs.hand.attack = false;
            }
        }

        pub fn handleUse(self: *@This(), pressed: bool) void {
            const inputs = &self.input_manager;
            if (pressed) {
                inputs.pending.use += 1;
                inputs.hand.use = true;
            } else {
                inputs.hand.use = false;
            }
        }

        pub fn handleHotbarScroll(self: *@This(), scroll: i32) void {
            const player = &self.world.player;
            player.hotbar_slot += @intCast(@mod(scroll, 9));
            player.hotbar_slot = @mod(player.hotbar_slot, 9);
        }

        pub fn handleTextInput(self: *@This(), io: std.Io, allocator: std.mem.Allocator, codepoint: u21) !void {
            const screen_input = @import("screen_input.zig");
            try screen_input.handleChar(io, allocator, self, codepoint);
        }

        pub fn handleKey(self: *@This(), io: std.Io, allocator: std.mem.Allocator, key_event: logical_input.KeyEvent) !void {
            const interactions = @import("interactions.zig");
            const screen_input = @import("screen_input.zig");

            const player = &self.world.player;
            const inputs = &self.input_manager;
            const key = key_event.key;
            const is_press = key_event.action == .press;
            if (is_press and key == .delete_text and self.world.screen != .none) {
                try screen_input.handleTextBackspace(io, allocator, self);
                return;
            }
            if (is_press and self.world.screen == .sign_editor) {
                switch (key) {
                    .previous_sign_line => {
                        screen_input.handleSignRow(self, -1);
                        return;
                    },
                    .next_sign_line => {
                        screen_input.handleSignRow(self, 1);
                        return;
                    },
                    else => {},
                }
            }
            if (self.world.screen == .container) {
                switch (key) {
                    .hotbar_1, .hotbar_2, .hotbar_3, .hotbar_4, .hotbar_5, .hotbar_6, .hotbar_7, .hotbar_8, .hotbar_9 => |num| {
                        if (!is_press) return;
                        try screen_input.handleContainerHotbarKey(
                            io,
                            allocator,
                            self,
                            @intCast(@backingInt(num) - @backingInt(logical_input.Key.hotbar_1)),
                            key_event.hovered_slot,
                        );
                        return;
                    },
                    .drop => {
                        if (!is_press) return;
                        try screen_input.handleContainerDropKey(io, allocator, self, key_event.hovered_slot, key_event.control);
                        return;
                    },
                    else => {},
                }
            }
            switch (key) {
                .close_screen => if (is_press) try interactions.closeScreen(io, allocator, self),
                .open_screen => if (is_press) try interactions.openScreen(io, allocator, self),
                .exit_application => if (is_press) main.signalExit(),
                .move_forward => inputs.movement.forward = is_press,
                .move_left => inputs.movement.left = is_press,
                .move_back => inputs.movement.back = is_press,
                .move_right => inputs.movement.right = is_press,
                .jump => inputs.movement.jump = is_press,
                .sneak => inputs.movement.sneak = is_press,
                .sprint => inputs.movement.sprint = is_press,
                .drop => if (is_press) {
                    inputs.pending.drop += 1;
                    inputs.hand.drop = true;
                } else {
                    inputs.hand.drop = false;
                },
                .hotbar_1, .hotbar_2, .hotbar_3, .hotbar_4, .hotbar_5, .hotbar_6, .hotbar_7, .hotbar_8, .hotbar_9 => |num| {
                    if (is_press) player.hotbar_slot = @intCast(@backingInt(num) - @backingInt(logical_input.Key.hotbar_1));
                },
                .delete_text, .previous_sign_line, .next_sign_line => {},
            }
        }

        pub const InputManager = struct {
            cooldown: struct {
                attack: usize = 0,
                auto_use: usize = 0,
                mining: usize = 0,
                auto_jump: usize = 0,
            } = .{},
            hand: struct {
                attack: bool = false,
                use: bool = false,
                pick: bool = false,
                drop: bool = false,
            } = .{},
            pending: struct {
                drop: usize = 0,
                attack: usize = 0,
                use: usize = 0,
                pick: usize = 0,
            } = .{},
            movement: struct {
                forward: bool = false,
                left: bool = false,
                right: bool = false,
                back: bool = false,
                jump: bool = false,
                sneak: bool = false,
                sprint: bool = false,
                pub fn steer(self: @This()) Vector2xz(f32) {
                    return .{
                        .x = @floatFromInt(@as(i2, @intFromBool(self.left)) - @as(i2, @intFromBool(self.right))),
                        .z = @floatFromInt(@as(i2, @intFromBool(self.forward)) - @as(i2, @intFromBool(self.back))),
                    };
                }
            } = .{},
        };
    };

    pub const State = std.meta.Tag(@This());

    ///Handle inputs, and tick world if necessary
    pub fn updateGame(self: *@This(), io: std.Io) !void {
        switch (self.*) {
            .game => |*game| {
                const ticks_elapsed, game.partial_tick = game.world.tick_timer.advance(io);
                if (ticks_elapsed == 0) return;

                // Do logging
                logTickStatistics(game.partial_tick, ticks_elapsed);

                for (0..ticks_elapsed) |_| {
                    const tick_zone = main.tracy.Zone.begin(.{ .name = "World tick", .src = @src(), .color = .green });
                    defer tick_zone.end();

                    const start: std.Io.Clock.Timestamp = .now(io, .cpu_thread);
                    defer std.log.scoped(.tick_timing_noisy).debug("tick took {} ms", .{@as(f128, start.untilNow(io).raw.nanoseconds) / std.time.ns_per_ms});

                    game.world.pick();
                    try game.handleInputOnTick(io, game.gpa);
                    try game.world.tick(io, game.gpa, game);
                }
            },
            else => unreachable,
        }
    }

    /// Handles incoming packets and disconnects if connection is closed
    pub fn tickConnection(self: *@This(), io: std.Io) !void {
        const gpa, const connection_handle, const incoming_packets, const incoming_allocator = switch (self.*) {
            inline .game, .connecting => |client_state| .{
                client_state.gpa,
                client_state.connection_handle,
                &client_state.connection_handle.connection.incoming_packets,
                &client_state.connection_handle.connection.incoming_allocator,
            },
            else => unreachable,
        };

        // Read and handle incoming s2c packets
        while (true) {
            var s2c_packet, const tail_mark = incoming_packets.pop() orelse break;
            defer incoming_allocator.freeFromTail(tail_mark);

            const zone = main.tracy.Zone.begin(.{ .name = "Handle S2C packet", .src = @src(), .color = .light_green });
            defer zone.end();
            zone.text(@tagName(std.meta.activeTag(s2c_packet)));

            std.log.scoped(.handle_packet_main).debug("handling packet - {s}", .{@tagName(std.meta.activeTag(s2c_packet))});

            switch (s2c_packet) {
                // Specific packet type must be comptime known, thus inline else is necessary
                inline else => |*specific_packet| {
                    // Eliminate packets at comptime to prevent a compile error
                    if (specific_packet.handle_on_network_thread) unreachable;
                    try specific_packet.handleOnMainThread(
                        io,
                        gpa,
                        switch (self.*) {
                            specific_packet.required_client_state => |*client_state| client_state,
                            else => {
                                std.log.err("expected {} for packet {s}", .{ specific_packet.required_client_state, @tagName(std.meta.activeTag(s2c_packet)) });
                                continue;
                            },
                        },
                    );
                },
            }
        }

        if (connection_handle.connection.wants_disconnect.load(.acquire)) {
            self.disconnect(io);
            main.signalExit();
        }
    }

    pub fn disconnect(self: *@This(), io: std.Io) void {
        switch (self.*) {
            .game => |*game| {
                const gpa = game.gpa;

                std.log.scoped(.client).debug("total delay: {d} ms", .{game.tick_delay});
                std.log.scoped(.client).info("main thread terminating connection", .{});
                game.connection_handle.disconnect(io, gpa);
                game.world.deinit(gpa);
                self.* = .{ .idle = .{
                    .gpa = gpa,
                } };
            },
            .connecting => |*connecting| {
                const gpa = connecting.gpa;

                std.log.scoped(.client).info("main thread terminating connection", .{});
                connecting.connection_handle.disconnect(io, gpa);
                self.* = .{ .idle = .{
                    .gpa = gpa,
                } };
            },
            else => unreachable,
        }
    }

    pub fn logTickStatistics(partial_tick: f64, ticks_elapsed: usize) void {
        const late_tick_threshold_ms: f64 = 10.0;
        const ms_behind = partial_tick * 50.0;
        if (ms_behind > late_tick_threshold_ms) {
            std.log.scoped(.tick_late).info("late tick: {d} ms behind", .{ms_behind});
        } else {
            std.log.scoped(.tick_on_time).debug("on time: {d} ms behind", .{ms_behind});
        }
        if (ticks_elapsed > 1) std.log.scoped(.tick_late).warn("lag spike - ticking {} times at once", .{ticks_elapsed});
    }
};

const std = @import("std");

const main = @import("main");

const logical_input = @import("logical_input.zig");

const Vector2xy = main.Vector2xy;
const Vector2xz = main.Vector2xz;
const World = main.World;
const Connection = main.network.Connection;
const Session = main.network.Session;
