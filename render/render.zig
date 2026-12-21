pub var window_input: WindowInput = undefined;
pub var renderer: Renderer = undefined;

pub const event_listeners = .{
    onStartup,
    onFrame,
    onTickInput,
    onChunkUpdate,
    onUnloadChunk,
    onBlockUpdate,
    onExit,
};

pub fn onStartup(startup: Events.Startup) !void {
    const gpa = startup.gpa;
    glfw_helper.setGlfwErrorCallback();
    try glfw_helper.initGlfw();

    const window = try glfw_helper.initGlfwWindow(switch (build_options.graphics) {
        .normal => true,
        .silent => false,
        .headless => comptime unreachable,
    });
    window.setInputModeCursor(.disabled);

    try glfw_helper.loadGlPointers();
    glfw_helper.setGlErrorCallback();

    window_input = .init(gpa, window);
    window_input.setGlfwInputCallbacks();

    renderer = try .init(startup.io, gpa);
}

pub fn onFrame(frame: Events.Frame) !void {
    if (window_input.window.shouldClose()) {
        main.signalExit();
    }
    const client = frame.client;
    {
        const zone = tracy.Zone.begin(.{ .name = "Poll events", .src = @src(), .color = .light_blue });
        defer zone.end();
        glfw.pollEvents();
    }
    switch (client.*) {
        .game => {},
        else => window_input.raw_queue.clear(),
    }

    switch (client.*) {
        .idle => gl.clearColor(1.0, 0.75, 0.75, 1),
        .connecting => gl.clearColor(0.75, 1.0, 0.75, 1),
        .game => gl.clearColor(0.72, 0.77, 0.92, 1),
    }
    {
        const zone: tracy.Zone = .begin(.{ .name = "Clear", .src = @src(), .color = .light_blue });
        defer zone.end();
        gl.clear(.{ .color = true, .depth = true });
    }

    switch (client.*) {
        .game => |*game| {
            try handleInputIngame(frame.io, frame.gpa, game);
            const start: std.Io.Timestamp = .now(frame.io, .real);

            try renderer.updateAndDispatchDirtySections(frame.io, start, &game.world);
            try renderer.uploadCompilationResults(frame.io, frame.gpa, start);
            try renderer.renderFrame(frame.io, frame.gpa, game);
        },
        .connecting => |*connecting_game| {
            handleInputConnecting(connecting_game);
        },
        .idle => |*idle_game| {
            handleInputIdle(idle_game);
        },
    }
    {
        const zone = tracy.Zone.begin(.{ .name = "Swap buffers", .src = @src(), .color = .light_blue });
        defer zone.end();
        window_input.window.swapBuffers();
    }
}

pub fn onTickInput(event: Events.TickInput) !void {
    try input_translation.handleTickInput(event, &window_input.raw_queue);
}

pub fn onChunkUpdate(chunk_update: Events.ChunkUpdate) !void {
    try renderer.onChunkUpdate(chunk_update.gpa, chunk_update.chunk_pos);
}

pub fn onUnloadChunk(unload_chunk: Events.UnloadChunk) !void {
    try renderer.onUnloadChunk(unload_chunk.chunk_pos);
}

pub fn onBlockUpdate(block_update: Events.BlockUpdate) !void {
    try renderer.onBlockUpdate(block_update.block_pos);
}

pub fn onExit(exit: Events.Exit) !void {
    try renderer.deinit(exit.io, exit.gpa);
    window_input.deinit();
    if (renderer.gpu_memory_allocator.detectLeaks()) std.log.scoped(.render).err("gpu memory leak detected", .{});
}

pub fn handleInputIdle(_: *const Client.Idle) void {
    while (window_input.events.popFront()) |event| {
        switch (event) {
            .key => |key| {
                switch (key.key) {
                    .escape => window_input.window.setShouldClose(true),
                    else => {},
                }
            },
            .content_scale => |content_scale| {
                std.log.scoped(.window).info("content scale: {[x]}x{[y]}", content_scale);
            },
            .framebuffer_size => |framebuffer_size| {
                std.log.scoped(.window).info("framebuffer size: {[x]}x{[y]}", framebuffer_size);
                gl.viewport(0, 0, framebuffer_size.x, framebuffer_size.y);
            },
            else => {},
        }
    }
}

pub fn handleInputConnecting(_: *const Client.Connecting) void {
    while (window_input.events.popFront()) |event| {
        switch (event) {
            .key => |key| {
                switch (key.key) {
                    .escape => window_input.window.setShouldClose(true),
                    else => {},
                }
            },
            .content_scale => |content_scale| {
                std.log.scoped(.window).info("content scale: {[x]}x{[y]}", content_scale);
            },
            .framebuffer_size => |framebuffer_size| {
                std.log.scoped(.window).info("framebuffer size: {[x]}x{[y]}", framebuffer_size);
                gl.viewport(0, 0, framebuffer_size.x, framebuffer_size.y);
            },
            else => {},
        }
    }
}

var ignore_next_mouse_delta = false;

pub fn handleInputIngame(io: std.Io, gpa: std.mem.Allocator, game: *Client.Game) !void {
    const zone: tracy.Zone = .begin(.{ .name = "Handle input", .src = @src(), .color = .light_blue });
    defer zone.end();

    const frame_mouse_pos = gui.guiSpaceFromClipSpace(window_input.mousePosInClipSpace(), window_input.window_size);
    const shift_down = window_input.keys.contains(.left_shift);
    const control_down = window_input.keys.contains(.left_control);

    var cursor_delta: Vector2xy(f64) = .origin;
    while (window_input.events.popFront()) |event| {
        switch (event) {
            .key => |key| {
                if (key.action == .repeat) continue;
                if (key.action == .press) {
                    switch (key.key) {
                        .tab => if (window_input.maximized) window_input.window.restore() else window_input.window.maximize(),
                        .h => renderer.debug_options.chunk_borders = !renderer.debug_options.chunk_borders,
                        .e => renderer.debug_options.inventory = !renderer.debug_options.inventory,
                        .f => {
                            renderer.debug_options.terrain_draw_mode = switch (renderer.debug_options.terrain_draw_mode) {
                                .fill => .line,
                                .line => .fill,
                                .point => unreachable,
                            };
                        },
                        .k => try renderer.recompileAllChunks(io, gpa),
                        .r => {
                            std.log.scoped(.render).info("reloading shaders", .{});
                            renderer.terrain_program.delete();
                            renderer.debug_program.delete();
                            renderer.terrain_program = try Renderer.initProgram(io, gpa, "shader/terrain.glsl.vert", "shader/terrain.glsl.frag");
                            renderer.debug_program = try Renderer.initProgram(io, gpa, "shader/debug.glsl.vert", "shader/debug.glsl.frag");
                        },
                        .o => renderer.occlusion_culling = !renderer.occlusion_culling,
                        else => {},
                    }
                }
                const key_action: raw_input.KeyAction = switch (key.action) {
                    .press => .press,
                    .release => .release,
                    .repeat => unreachable,
                };
                try window_input.raw_queue.queueKey(gpa, key.key, key_action, shift_down, control_down, frame_mouse_pos);
            },
            .char => |codepoint| try window_input.raw_queue.queueChar(gpa, codepoint),
            .mouse_button => |button| {
                if (button.action == .repeat) continue;
                const mouse_button: raw_input.MouseButton = switch (button.button) {
                    .left => .left,
                    .right => .right,
                    .middle => .middle,
                    else => continue,
                };
                const button_action: raw_input.ButtonAction = switch (button.action) {
                    .press => .press,
                    .release => .release,
                    .repeat => unreachable,
                };
                try window_input.raw_queue.queueMouseButton(gpa, mouse_button, button_action, frame_mouse_pos, shift_down, glfw.getTime());
            },
            .cursor_pos => |cursor_event| {
                try window_input.raw_queue.queueCursorPos(gpa, frame_mouse_pos);
                if (game.world.screen != .none) continue;
                if (ignore_next_mouse_delta) {
                    ignore_next_mouse_delta = false;
                    continue;
                }
                cursor_delta = .add(cursor_delta, cursor_event.delta);
            },
            .scroll => |scroll| {
                try window_input.raw_queue.queueScroll(gpa, @round(scroll.y));
            },
            .content_scale => |content_scale| {
                std.log.scoped(.window).info("content scale: {[x]}x{[y]}", content_scale);
            },
            .framebuffer_size => |framebuffer_size| {
                std.log.scoped(.window).info("framebuffer size: {[x]}x{[y]}", framebuffer_size);
                gl.viewport(0, 0, framebuffer_size.x, framebuffer_size.y);
            },
            else => {},
        }
    }

    const target: glfw.Window.InputModeCursor = if (game.world.screen != .none) .normal else .disabled;
    if (window_input.last_set_mouse_input_mode != target) {
        ignore_next_mouse_delta = true;
        window_input.last_set_mouse_input_mode = target;
        window_input.window.setInputModeCursor(target);
    }

    if (game.world.screen != .none) return;

    game.handleRotate(.round(cursor_delta));
}

test {
    try glfw_helper.initGlfw();
    _ = try glfw_helper.initGlfwWindow(false);
    try glfw_helper.loadGlPointers();

    _ = GpuMemoryAllocator;
}

const std = @import("std");

const build_options = @import("build_options");
const quarantine = @import("llm-code-quarantine");
const glfw = @import("mach-glfw");
const main = @import("main");
const tracy = @import("tracy");
const gl = @import("zgl");

pub const GpuMemoryAllocator = @import("GpuMemoryAllocator.zig");
pub const Renderer = @import("Renderer.zig");
pub const WindowInput = @import("WindowInput.zig");
pub const glfw_helper = @import("glfw_helper.zig");
pub const gui = @import("gui.zig");
pub const input_translation = @import("input_translation.zig");
pub const mesher = @import("mesher/mesher.zig");
pub const raw_input = @import("raw_input.zig");
pub const resource_pack = @import("resource_pack/resource_pack.zig");

pub const FpsCounter = quarantine.FpsCounter;
pub const Frustum = quarantine.Frustum;
const Client = main.Client;
const Events = main.Events;
const Vector2xy = main.Vector2xy;
