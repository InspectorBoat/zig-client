menu_network_id: u8,
menu_type: []const u8,
display_name: []const u8,
size: i32,
owner_network_id: i32,

comptime handle_on_network_thread: bool = false,
comptime required_client_state: Client.State = .game,

pub fn decode(allocator: std.mem.Allocator, buffer: *S2C.ReadBuffer) !@This() {
    const menu_network_id = try buffer.read(u8);
    const menu_type = try buffer.allocString(allocator, 32);
    const display_name = try buffer.allocString(allocator, 32767);
    const size = try buffer.read(u8);
    const owner_network_id = if (std.mem.eql(u8, menu_type, "EntityHorse")) try buffer.read(i32) else undefined;
    return .{
        .menu_network_id = menu_network_id,
        .menu_type = menu_type,
        .display_name = display_name,
        .size = size,
        .owner_network_id = owner_network_id,
    };
}

pub fn handleOnMainThread(self: *@This(), io: std.Io, allocator: std.mem.Allocator, game: *Client.Game) !void {
    const menu_type = self.menu_type;
    const menu_network_id: u8 = self.menu_network_id;
    const player_inventory = game.world.main_inventory;
    const size: usize = @intCast(@max(self.size, 0));

    const menu =
        if (std.mem.eql(u8, menu_type, "minecraft:container"))
            try Menu.init.chest(allocator, menu_network_id, player_inventory, size)
        else if (std.mem.eql(u8, menu_type, "minecraft:villager"))
            try Menu.init.trader(allocator, menu_network_id, player_inventory)
        else if (std.mem.eql(u8, menu_type, "EntityHorse"))
            if (game.world.getEntityByNetworkId(self.owner_network_id)) |owner|
                if (owner.* == .equine)
                    try Menu.init.horse(allocator, menu_network_id, player_inventory, (size -| 2) / 5, self.owner_network_id) // TODO: FIX
                else
                    return
            else
                return
        else if (size == 0)
            if (std.mem.eql(u8, menu_type, "minecraft:crafting_table"))
                try Menu.init.craftingTable(allocator, menu_network_id, player_inventory)
            else if (std.mem.eql(u8, menu_type, "minecraft:enchanting_table"))
                try Menu.init.enchanting(allocator, menu_network_id, player_inventory)
            else if (std.mem.eql(u8, menu_type, "minecraft:anvil"))
                try Menu.init.anvil(allocator, menu_network_id, player_inventory)
            else {
                game.world.getMenuPtr().network_id = menu_network_id;
                return;
            }
        else if (std.mem.eql(u8, menu_type, "minecraft:chest"))
            try Menu.init.chest(allocator, menu_network_id, player_inventory, size)
        else if (std.mem.eql(u8, menu_type, "minecraft:hopper"))
            try Menu.init.hopper(allocator, menu_network_id, player_inventory, size)
        else if (std.mem.eql(u8, menu_type, "minecraft:furnace"))
            try Menu.init.furnace(allocator, menu_network_id, player_inventory)
        else if (std.mem.eql(u8, menu_type, "minecraft:brewing_stand"))
            try Menu.init.brewing(allocator, menu_network_id, player_inventory)
        else if (std.mem.eql(u8, menu_type, "minecraft:beacon"))
            try Menu.init.beacon(allocator, menu_network_id, player_inventory)
        else if (std.mem.eql(u8, menu_type, "minecraft:dispenser") or std.mem.eql(u8, menu_type, "minecraft:dropper"))
            try Menu.init.dispenser(allocator, menu_network_id, player_inventory, size)
        else
            try Menu.init.chest(allocator, menu_network_id, player_inventory, size);

    if (game.world.screen == .sign_editor) {
        const editor = &game.world.screen.sign_editor;
        try editor.sendUpdate(io, game);
    }
    game.world.openMenu(allocator, .{ .other = menu });
}

const std = @import("std");

const main = @import("main");

const Client = main.Client;
const Menu = main.Menu;
const S2C = main.network.packet.S2C;
