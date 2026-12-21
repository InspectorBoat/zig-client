network_id: u8,
slots: []Slot,
drag_state: DragState = .none,
next_transaction_id: i16 = 0,
owned_inventories: []*Inventory = &.{},
kind: Kind,

pub const Kind = union(enum) {
    player: Player,
    crafting_table: CraftingTable,
    chest: Chest,
    hopper: Hopper,
    anvil: Anvil,
    brewing_stand: Brewing,
    horse: Horse,
    furnace: Furnace,
    enchanting_table: Enchanting,
    beacon: Beacon,
    villager: Villager,
    dispenser: Dispenser,
    creative_inventory: Creative,

    pub const Player = struct {
        crafting_inventory: *Inventory,
        crafting_result_inventory: *Inventory,
    };

    pub const CraftingTable = struct {
        crafting_inventory: *Inventory,
        result_inventory: *Inventory,
    };

    pub const Chest = struct {
        inventory: *Inventory,
        rows: usize,
    };

    pub const Hopper = struct {
        inventory: *Inventory,
        slot_count: usize,
    };

    pub const Dispenser = struct {
        inventory: *Inventory,
    };

    pub const Furnace = struct {
        inventory: *Inventory,
        fuel_time: i32 = 0,
        total_fuel_time: i32 = 0,
        cook_time: i32 = 0,
        total_cook_time: i32 = 0,
    };

    pub const Anvil = struct {
        repair_inventory: *Inventory,
        result_inventory: *Inventory,
        repair_cost: i32 = 0,
        min_repair_item_count: i32 = 0,
        item_name: ?[]const u8 = null,
    };

    pub const Enchanting = struct {
        inventory: *Inventory,
        costs: [3]i32 = @splat(0),
        clues: [3]i32 = @splat(-1),
        seed: i32 = 0,
    };

    pub const Brewing = struct {
        inventory: *Inventory,
        timer: i32 = 0,
    };

    pub const Beacon = struct {
        inventory: *Inventory,
    };

    pub const Villager = struct {
        inventory: *Inventory,
        selected_offer: usize = 0,
        offer: ?TradeOffer = null,

        pub const TradeOffer = struct {
            primary_item: Item,
            primary_count: i32,
            secondary_item: ?Item = null,
            secondary_count: i32 = 0,
        };
    };

    pub const Horse = struct {
        inventory: *Inventory,
        horse_network_id: ?i32 = null,
        rows: usize,
        can_have_armor: bool = true,
    };

    pub const Creative = struct {};
};

pub const DragState = union(enum) {
    none,
    dragging: struct { mode: Action.Drag.Mode, slot_indices: std.bit_set.Array(u64, 256) = .empty },
};

pub const SlotIndex = enum(u8) { _ };

pub const ArmorType = enum(std.meta.Tag(SlotIndex)) {
    helmet = 5,
    chestplate = 6,
    leggings = 7,
    boots = 8,
};

pub const Slot = struct {
    role: Slot.Role,
    backer: *Inventory,
    index_into_backer: u8,

    pub const Role = union(enum) {
        generic,
        armor: ArmorType,
        crafting_result,
        furnace_input,
        furnace_fuel,
        furnace_result,
        trade_result,
        beacon_payment,
        brewing_ingredient,
        brewing_potion,
        creative_inventory,
        anvil_input,
        anvil_result,
        enchanting_item,
        enchanting_lapis,
        horse_saddle,
        horse_armor,

        pub fn isResult(self: @This()) bool {
            return switch (self) {
                .crafting_result, .furnace_result, .trade_result, .anvil_result => true,
                else => false,
            };
        }

        pub fn isItemAllowed(self: @This(), stack: Item.Stack) bool {
            const item = stack.item;
            return switch (self) {
                .armor => |armor| item.armorSlot() == armor,
                .furnace_fuel => item.isFuel() or item == .bucket,
                .beacon_payment => item == .emerald or item == .diamond or item == .gold_ingot or item == .iron_ingot,
                .brewing_ingredient => item.isPotionIngredient(stack.metadata),
                .brewing_potion => item == .potion or item == .glass_bottle,
                .enchanting_item => true,
                .enchanting_lapis => item == .dye and stack.metadata == 4,
                .horse_saddle => item == .saddle,
                .horse_armor => item == .iron_horse_armor or item == .golden_horse_armor or item == .diamond_horse_armor,
                .crafting_result, .furnace_result, .trade_result, .anvil_result => false,
                else => true,
            };
        }

        pub fn maxStackSize(self: @This(), item: Item) i32 {
            return switch (self) {
                .armor, .beacon_payment, .brewing_potion, .enchanting_item, .horse_saddle, .horse_armor => 1,
                .furnace_fuel => if (item == .bucket) 1 else 64,
                else => 64,
            };
        }

        test "slot role isItemAllowed" {
            const stone: Item.Stack = .{ .nbt = null, .item = .stone, .size = 1, .metadata = 0 };
            const result_slots: [3]Slot.Role = .{ .crafting_result, .furnace_result, .anvil_result };
            for (result_slots) |result_slot| try std.testing.expect(!result_slot.isItemAllowed(stone));

            const helmet_slot: Slot.Role = .{ .armor = .helmet };
            try std.testing.expect(helmet_slot.isItemAllowed(.{ .nbt = null, .item = .diamond_helmet, .size = 1, .metadata = 0 }));
            try std.testing.expect(!helmet_slot.isItemAllowed(.{ .nbt = null, .item = .diamond_boots, .size = 1, .metadata = 0 }));
            try std.testing.expectEqual(1, helmet_slot.maxStackSize(.diamond_helmet));

            const fuel_slot: Slot.Role = .furnace_fuel;
            try std.testing.expect(fuel_slot.isItemAllowed(.{ .nbt = null, .item = .planks, .size = 1, .metadata = 0 }));
            try std.testing.expect(fuel_slot.isItemAllowed(.{ .nbt = null, .item = .crafting_table, .size = 1, .metadata = 0 }));
            try std.testing.expect(fuel_slot.isItemAllowed(.{ .nbt = null, .item = .bucket, .size = 1, .metadata = 0 }));
            try std.testing.expect(!fuel_slot.isItemAllowed(.{ .nbt = null, .item = .water_bucket, .size = 1, .metadata = 0 }));
            try std.testing.expect(fuel_slot.isItemAllowed(.{ .nbt = null, .item = .lava_bucket, .size = 1, .metadata = 0 }));
            try std.testing.expect(fuel_slot.isItemAllowed(.{ .nbt = null, .item = .coal, .size = 1, .metadata = 0 }));
            const payment_slot: Slot.Role = .beacon_payment;
            try std.testing.expect(payment_slot.isItemAllowed(.{ .nbt = null, .item = .emerald, .size = 1, .metadata = 0 }));
            try std.testing.expect(!payment_slot.isItemAllowed(stone));
            const potion_slot: Slot.Role = .brewing_potion;
            try std.testing.expect(potion_slot.isItemAllowed(.{ .nbt = null, .item = .potion, .size = 1, .metadata = 0 }));
            try std.testing.expect(!potion_slot.isItemAllowed(stone));
        }
    };
};

pub const Action = union(Action.Type) {
    /// interact with the hovered slot
    /// if the slot index is null:
    ///     throw (all or one) of the items held by the cursor out of the inventory
    /// if the cursor slot is empty: try to pick up (all or half) of the items in the hovered slot
    /// if the hovered slot is empty: try to deposit the (all or one) of the cursor items into the hovered slot
    /// if both the cursor and the hovered slot contain items:
    ///     if the hovered slot is the result of a crafting operation, try to pick up (all) of the slot's items into the cursor
    ///     if the hovered slot's items and the cursor's items are mergable, try to deposit (all or one) of the cursor's items into the slot
    ///     otherwise, try to swap the cursor and the hovered slot's items
    click: Click,
    /// shift-click an item between two areas of the menu
    quick_move: QuickMove,
    /// swap hovered slot with hotbar slot (0-8), indexed directly into the player inventory
    /// ignores slot-specific *size* restrictions
    hotbar_swap: HotbarSwap,
    /// clone the hovered slot into the cursor
    /// creative mode only
    clone: Clone,
    /// throw the items in the hovered slot out of the inventory
    throw: Throw,
    /// spread the cursor's held stack between slots
    /// there are three modes:
    ///     single - drops a single item per stack
    ///     split - spread the stack evenly
    ///     duplicate - duplicate a full stack to each slot, creative only
    drag: Drag,
    /// collect the matching stacks of the hovered slot into the cursor
    collect: Collect,

    pub const Type = enum(i8) {
        click = 0,
        quick_move = 1,
        hotbar_swap = 2,
        clone = 3,
        throw = 4,
        drag = 5,
        collect = 6,
    };

    pub const Click = struct {
        maybe_slot_index: ?SlotIndex,
        count: enum(u1) { all = 0, one_or_half = 1 },
    };
    pub const QuickMove = struct {
        slot_index: SlotIndex,
    };
    pub const HotbarSwap = struct {
        slot_index: SlotIndex,
        hotbar_slot: u4,
    };
    pub const Clone = struct {
        slot_index: SlotIndex,
    };
    pub const Throw = struct {
        slot_index: SlotIndex,
        count: enum(u1) { one = 0, all = 1 },
    };
    pub const Drag = union(Drag.Stage) {
        pub const Stage = enum(i8) { begin = 0, add_slot = 1, finish = 2 };
        pub const Mode = enum(i8) { split = 0, single = 1, duplicate = 2 };

        begin: Mode,
        add_slot: SlotIndex,
        finish,
    };
    pub const Collect = struct {
        slot_index: SlotIndex,
    };

    pub fn performOn(self: @This(), allocator: std.mem.Allocator, world: *World, menu: *Menu) !?Item.Stack {
        if (menu.drag_state != .none and self != .drag) {
            std.log.scoped(.menu).warn("drag interrupted", .{});
            menu.drag_state = .none;
        }
        switch (self) {
            .click => |click| {
                const slot_index = click.maybe_slot_index orelse {
                    // throw cursor stack
                    switch (click.count) {
                        .all => {
                            world.maybe_cursor_stack = null;
                        },
                        .one_or_half => if (world.maybe_cursor_stack) |*cursor_stack| {
                            cursor_stack.size -= 1;
                            if (cursor_stack.size <= 0) world.maybe_cursor_stack = null;
                        },
                    }

                    return null;
                };
                const count = click.count;

                const slot = menu.slots[@backingInt(slot_index)];

                const maybe_slot_stack = menu.getSlotPtr(slot_index);
                const maybe_cursor_stack = &world.maybe_cursor_stack;

                const original: ?Item.Stack = try .dupe(allocator, maybe_slot_stack.*);

                // slot is empty, so just try to drop the cursor stack (if it's allowed)
                if (maybe_slot_stack.* == null) {
                    if (maybe_cursor_stack.*) |*cursor_stack| if (menu.isItemAllowed(slot_index, cursor_stack.*)) {
                        const deposit_count = @min(
                            if (count == .all) cursor_stack.size else 1,
                            menu.maxStackSize(slot_index, cursor_stack.item),
                            cursor_stack.item.maxStackSize(),
                        );
                        maybe_slot_stack.* = try cursor_stack.split(allocator, deposit_count);
                        if (cursor_stack.size == 0) maybe_cursor_stack.* = null;
                    };
                }
                // check if we can take items from the slot before continuing
                else if (menu.canPickUp(slot_index, &world.player)) {
                    const slot_stack = &maybe_slot_stack.*.?;
                    // if cursor is empty, try to pick up the items in the slot
                    if (maybe_cursor_stack.* == null) {
                        // crafting result slots force all-or-nothing pickup
                        const whole_stack = count == .all or (slot.role.isResult() and slot.role != .furnace_result);
                        const withdrawal_count = if (whole_stack) slot_stack.size else @divCeil(slot_stack.size, 2);
                        // TODO: use this logic instead for correctness with crafting operations
                        // slot.removeItem(withdrawal_count);
                        maybe_cursor_stack.* = try slot_stack.split(allocator, withdrawal_count);
                        if (slot_stack.size == 0) {
                            maybe_slot_stack.* = null;
                        }
                        menu.onItemRemoved(allocator, world, slot_index);
                    } else {
                        const cursor_stack = &maybe_cursor_stack.*.?;
                        // check if we can put items into the slot before continuing
                        if (menu.isItemAllowed(slot_index, cursor_stack.*)) {
                            // if we can merge, try to merge cursor into slot
                            if (Item.Stack.canMerge(cursor_stack.*, slot_stack.*)) {
                                const deposit_count = @min(
                                    if (count == .all) cursor_stack.size else 1,
                                    menu.maxStackSize(slot_index, cursor_stack.item) - slot_stack.size,
                                    cursor_stack.item.maxStackSize() - slot_stack.size,
                                );
                                cursor_stack.size -= deposit_count;
                                if (cursor_stack.size == 0) maybe_cursor_stack.* = null;
                                slot_stack.size += deposit_count;
                            }
                            // otherwise, just swap them
                            else if (cursor_stack.size <= menu.maxStackSize(slot_index, cursor_stack.item)) {
                                const tmp = cursor_stack.*;
                                cursor_stack.* = slot_stack.*;
                                slot_stack.* = tmp;
                            }
                        }
                        // This branch is only reached when the stacks match but the slot
                        // refused the deposit above because isItemAllowed returned false.
                        // This branch is intended for output slots, as their item was made
                        // by the recipe, not placed there by the player. This is also why
                        // this operation is all-or-nothing, since you can't perform half a
                        // recipe
                        else if (Item.Stack.canMerge(cursor_stack.*, slot_stack.*) and
                            cursor_stack.item.maxStackSize() > 1)
                        {
                            const size = slot_stack.size;
                            if (size > 0 and size + cursor_stack.size <= cursor_stack.item.maxStackSize()) {
                                cursor_stack.size += size;
                                menu.clearSlot(allocator, slot_index);
                                menu.onItemRemoved(allocator, world, slot_index);
                            }
                        }
                    }
                }
                return original;
            },
            .quick_move => |quick_move| {
                return try quickMove(allocator, quick_move, world, menu);
            },
            .hotbar_swap => |hotbar_swap| {
                const slot_index = hotbar_swap.slot_index;
                const hotbar_slot = hotbar_swap.hotbar_slot;

                // vanilla silently discards the action, but slot-clicking is entirely
                // client-driven so it should never happen anyways
                std.debug.assert(hotbar_slot <= 8);

                const slot = menu.slots[@backingInt(slot_index)];
                if (!menu.canPickUp(slot_index, &world.player)) return null;

                const maybe_slot_stack = menu.getSlot(slot_index);
                const maybe_hotbar_stack = world.main_inventory.stacks[hotbar_slot];

                if (maybe_slot_stack) |slot_stack| {
                    // We can directly swap if the hotbar is empty, or if the hovered slot
                    // belongs to the main inventory and accepts the hotbar item.
                    const hotbar_stack_fits_hovered_slot = maybe_hotbar_stack == null or
                        (slot.backer == world.main_inventory and menu.isItemAllowed(slot_index, maybe_hotbar_stack.?));

                    if (hotbar_stack_fits_hovered_slot) {
                        // swap stacks directly, without freeing
                        world.main_inventory.stacks[hotbar_slot] = slot_stack;
                        slot.backer.stacks[slot.index_into_backer] = maybe_hotbar_stack;
                    } else if (world.main_inventory.hasEmptyIndex()) {
                        world.main_inventory.stacks[hotbar_slot] = slot_stack;
                        // hotbar stack needs to be relocated
                        // TODO: add hotbar_stack to the main inventory, currently we just drop it which is incorrect
                        // slot.removeItem()
                        // world.main_inventory.addStack(maybe_hotbar_stack.?);
                    }
                } else if (maybe_hotbar_stack) |hotbar_stack| {
                    // the hovered slot is empty, so just try to move the hotbar stack in
                    if (menu.isItemAllowed(slot_index, hotbar_stack)) {
                        menu.setSlot(allocator, slot_index, maybe_hotbar_stack);
                        world.main_inventory.stacks[hotbar_slot] = null;
                    }
                }
            },
            .clone => |clone| {
                if (!world.player.abilities.creative_mode or world.maybe_cursor_stack != null) return null;
                var maybe_new_stack: ?Item.Stack = try .dupe(allocator, menu.getSlot(clone.slot_index));
                if (maybe_new_stack) |*new_stack| new_stack.size = new_stack.item.maxStackSize();
                world.maybe_cursor_stack = maybe_new_stack;
            },
            .throw => |throw| {
                if (!menu.canPickUp(throw.slot_index, &world.player)) return null;
                switch (throw.count) {
                    .all => menu.clearSlot(allocator, throw.slot_index),
                    .one => if (menu.getSlotPtr(throw.slot_index).*) |*item_stack| {
                        item_stack.size -= 1;
                        if (item_stack.size <= 0) menu.clearSlot(allocator, throw.slot_index);
                    },
                }
                menu.onItemRemoved(allocator, world, throw.slot_index);
            },
            .drag => |drag| {
                const cursor_item = world.maybe_cursor_stack orelse {
                    menu.drag_state = .none;
                    return null;
                };
                switch (drag) {
                    .begin => |mode| {
                        // vanilla just silently drops the action on an unexpected drag state,
                        // but slot-clicking is entirely client-driven so it should never happen anyways
                        std.debug.assert(menu.drag_state == .none);
                        menu.drag_state = .{ .dragging = .{ .mode = mode, .slot_indices = .empty } };
                    },
                    .add_slot => |slot_index| {
                        std.debug.assert(menu.drag_state == .dragging);
                        const dragging = &menu.drag_state.dragging;

                        if (dragging.slot_indices.count() >= cursor_item.size) return null;
                        if (!canDragOverSlot(menu, slot_index, cursor_item)) return null;

                        menu.drag_state.dragging.slot_indices.set(@backingInt(slot_index));
                    },
                    .finish => {
                        std.debug.assert(menu.drag_state == .dragging);

                        const dragging = &menu.drag_state.dragging;
                        // this cannot be an assert because the server could update our cursor item
                        // in the middle of a drag
                        if (dragging.slot_indices.count() > cursor_item.size) return null;

                        // distribute items
                        var consumed: i32 = 0;

                        var iter = dragging.slot_indices.iterator(.{ .kind = .set });
                        while (iter.next()) |slot_index_raw| {
                            const slot_index: SlotIndex = @fromBackingInt(@intCast(slot_index_raw));
                            // revalidate each slot because the cursor item may have been changed by the server.
                            if (!canDragOverSlot(menu, slot_index, cursor_item)) continue;

                            const maybe_stack = menu.getSlotPtr(slot_index);
                            if (maybe_stack.* == null) {
                                maybe_stack.* = try Item.Stack.dupe(allocator, cursor_item);
                                maybe_stack.*.?.size = 0;
                            }
                            const stack = &maybe_stack.*.?;

                            const original_size = stack.size;

                            switch (menu.drag_state.dragging.mode) {
                                .single => stack.size += 1,
                                .split => stack.size += @divFloor(cursor_item.size, @as(i32, @intCast(dragging.slot_indices.count()))),
                                .duplicate => stack.size += if (world.player.abilities.creative_mode) stack.item.maxStackSize() else 1,
                            }

                            stack.size = @min(
                                stack.size,
                                menu.maxStackSize(slot_index, stack.item),
                                stack.item.maxStackSize(),
                            );

                            consumed += (stack.size - original_size);
                        }

                        world.maybe_cursor_stack.?.size -= consumed;
                        if (world.maybe_cursor_stack.?.size <= 0) {
                            Item.Stack.deinit(allocator, &world.maybe_cursor_stack);
                            world.maybe_cursor_stack = null;
                        }
                        menu.drag_state = .none;
                    },
                }
            },
            .collect => |collect| {
                const cursor_stack = &world.maybe_cursor_stack;
                const cursor = cursor_stack.* orelse return null;
                const hovered_stack = menu.getSlot(collect.slot_index);
                if (hovered_stack != null) return null;

                for (0..2) |pass| {
                    for (0..menu.slots.len) |i| {
                        const slot_index: SlotIndex = @fromBackingInt(@intCast(i));
                        if (!menu.canRemoveForPickupAll(cursor, slot_index)) continue;
                        const stack = menu.getSlotPtr(slot_index);
                        if (stack.* == null) continue;
                        const existing = &stack.*.?;
                        if (!canDragOverSlot(menu, slot_index, cursor)) continue;
                        if (pass == 0 and existing.size == existing.item.maxStackSize()) continue;
                        const room = cursor.item.maxStackSize() - cursor_stack.*.?.size;
                        if (room <= 0) return null;
                        const taken = @min(room, existing.size);
                        world.maybe_cursor_stack.?.size += taken;
                        existing.size -= taken;
                        if (existing.size == 0) stack.* = null;
                        menu.onItemRemoved(allocator, world, slot_index);
                    }
                }
            },
        }
        return null;
    }

    fn quickMove(allocator: std.mem.Allocator, quick_move: QuickMove, world: *World, menu: *Menu) !?Item.Stack {
        const index: usize = @backingInt(quick_move.slot_index);
        const slot = menu.slots[index];
        if (!menu.canPickUp(quick_move.slot_index, &world.player)) return null;
        const moved_stack = menu.getSlotPtr(quick_move.slot_index);
        const original = moved_stack.* orelse return null;
        const initial_stack = (try Item.Stack.dupe(allocator, original)).?;
        const item = original.item;

        var from: usize = 0;
        var to: usize = 0;
        var moved = false;

        switch (menu.kind) {
            .player, .creative_inventory => {
                switch (index) {
                    0 => {
                        from = 44;
                        to = 9;
                    },
                    1...8 => {
                        from = 9;
                        to = 44;
                    },
                    9...35 => {
                        from = 36;
                        to = 44;
                    },
                    36...44 => {
                        from = 9;
                        to = 35;
                    },
                    else => unreachable,
                }
                // shift-click armor from any other slot (except for the crafting result) into an empty armor slot.
                if (menu.kind == .player and (index != 0 and !(@backingInt(ArmorType.helmet) <= index and index <= @backingInt(ArmorType.boots)))) {
                    if (item.armorItemSlot()) |armor| {
                        const armor_index = @backingInt(armor);
                        if (menu.getSlot(@fromBackingInt(armor_index)) == null) {
                            from = armor_index;
                            to = armor_index;
                        }
                    }
                }
            },
            .chest, .hopper, .dispenser => {
                const n = menu.slots.len - 36;
                if (index < n) {
                    from = n + 35;
                    to = n;
                } else {
                    from = 0;
                    to = n -| 1;
                }
            },
            .crafting_table => switch (index) {
                0 => {
                    from = 45;
                    to = 10;
                },
                1...9 => {
                    from = 10;
                    to = 45;
                },
                10...36 => {
                    from = 37;
                    to = 45;
                },
                37...45 => {
                    from = 10;
                    to = 36;
                },
                else => return null,
            },
            .furnace => switch (index) {
                2 => {
                    from = 38;
                    to = 3;
                },
                0, 1 => {
                    from = 3;
                    to = 38;
                },
                3...29, 30...38 => {
                    if (item.isSmeltable(original.metadata)) {
                        from = 0;
                        to = 0;
                    } else if (item.isFuel()) {
                        from = 1;
                        to = 1;
                    } else if (index < 30) {
                        from = 30;
                        to = 38;
                    } else {
                        from = 3;
                        to = 29;
                    }
                },
                else => return null,
            },
            .anvil => switch (index) {
                2 => {
                    from = 38;
                    to = 3;
                },
                0, 1 => {
                    from = 3;
                    to = 38;
                },
                3...38 => {
                    from = 0;
                    to = 1;
                },
                else => return null,
            },
            .enchanting_table => switch (index) {
                0, 1 => {
                    from = 37;
                    to = 2;
                },
                2...37 => {
                    if (item == .dye and original.metadata == 4) {
                        // Vanilla merges blue dye into slot 1 (reverse range 2 -> 1).
                        from = 1;
                        to = 1;
                    } else {
                        if (menu.getSlot(@fromBackingInt(0)) != null) return null;
                        if (original.size == 1) {
                            // Vanilla copies the stack here; moving the sole owner is equivalent.
                            menu.setSlot(allocator, @fromBackingInt(0), original);
                            moved_stack.* = null;
                            moved = true;
                        } else if (original.size >= 1) {
                            menu.setSlot(allocator, @fromBackingInt(0), .{
                                .nbt = null,
                                .item = item,
                                .size = 1,
                                .metadata = original.metadata,
                            });
                            moved_stack.*.?.size -= 1;
                            moved = true;
                        }
                    }
                },
                else => return null,
            },
            .brewing_stand => switch (index) {
                0...3 => {
                    from = 39;
                    to = 4;
                },
                4...39 => {
                    if (menu.getSlot(@fromBackingInt(3)) == null and item.isPotionIngredient(original.metadata)) {
                        from = 3;
                        to = 3;
                    } else if (item == .potion or item == .glass_bottle) {
                        from = 0;
                        to = 2;
                    } else if (index < 31) {
                        from = 31;
                        to = 39;
                    } else {
                        from = 4;
                        to = 30;
                    }
                },
                else => return null,
            },
            .beacon => switch (index) {
                0 => {
                    from = 36;
                    to = 1;
                },
                1...36 => {
                    if (menu.getSlot(@fromBackingInt(0)) == null and
                        menu.isItemAllowed(@fromBackingInt(0), original) and original.size == 1)
                    {
                        from = 0;
                        to = 0;
                    } else if (index < 28) {
                        from = 28;
                        to = 36;
                    } else {
                        from = 1;
                        to = 27;
                    }
                },
                else => return null,
            },
            .horse => |horse| {
                const horse_count = 2 + horse.rows * 5;
                if (index < horse_count) {
                    from = menu.slots.len - 1;
                    to = horse_count;
                } else if (menu.isItemAllowed(@fromBackingInt(1), original) and
                    menu.getSlot(@fromBackingInt(1)) == null)
                {
                    from = 1;
                    to = 1;
                } else if (menu.isItemAllowed(@fromBackingInt(0), original)) {
                    from = 0;
                    to = 0;
                } else if (horse_count > 2) {
                    from = 2;
                    to = horse_count - 1;
                } else {
                    return null; // no chest
                }
            },
            .villager => switch (index) {
                2 => {
                    from = 38;
                    to = 3;
                },
                0, 1 => {
                    from = 3;
                    to = 38;
                },
                3...29 => {
                    from = 30;
                    to = 38;
                },
                30...38 => {
                    from = 3;
                    to = 29;
                },
                else => return null,
            },
        }

        if (!moved) try moveIntoRange(allocator, &moved_stack.*.?, menu, @fromBackingInt(@intCast(from)), @fromBackingInt(@intCast(to)));
        if (moved_stack.* == null or moved_stack.*.?.size == 0) menu.setSlot(allocator, quick_move.slot_index, null);

        // Only run the result-slot hook when the move actually succeeded
        if (slot.role.isResult() and (moved_stack.* == null or moved_stack.*.?.size != initial_stack.size)) {
            menu.onItemRemoved(allocator, world, quick_move.slot_index);
        }
        if (moved_stack.*) |remaining| {
            if (remaining.size == initial_stack.size) return null;
        }
        return initial_stack;
    }

    /// from...to is INCLUSIVE and `from` can be greater than `to`,
    /// in which case this function will iterate backwards
    fn moveIntoRange(allocator: std.mem.Allocator, stack: *Item.Stack, menu: *Menu, from: SlotIndex, to: SlotIndex) !void {
        const range: i32 = @backingInt(to) - @backingInt(from);
        if (stack.item.maxStackSize() > 1) {
            for (0..@abs(range) + 1) |i| {
                const offset: i32 = @as(i32, @intCast(i)) * std.math.sign(range);
                const slot_index: SlotIndex = @fromBackingInt(@intCast(@backingInt(from) + offset));
                const slot = menu.slots[@backingInt(slot_index)];
                if (slot.backer.stacks[slot.index_into_backer]) |*slot_stack| {
                    if (!menu.isItemAllowed(slot_index, stack.*) or !slot_stack.canMerge(stack.*)) continue;
                    // we need to make sure this behavior is correct even for
                    // negative stack sizes and overstacked items.
                    // if we didn't, we could write it simply as such:

                    // const deposit_count: i32 = @min(stack.size, slot_stack.item.maxStackSize() - slot_stack.size);
                    // stack.size -= deposit_count;
                    // slot_stack.size += deposit_count;
                    const max_stack_size = @min(slot_stack.item.maxStackSize(), menu.maxStackSize(slot_index, stack.item));
                    if (slot_stack.size + stack.size <= max_stack_size) {
                        slot_stack.size += stack.size;
                        stack.size = 0;
                        return;
                    } else if (slot_stack.size < max_stack_size) {
                        stack.size -= max_stack_size - slot_stack.size;
                        slot_stack.size = max_stack_size;
                        if (stack.size == 0) return;
                    }
                }
            }
        }
        for (0..@abs(range) + 1) |i| {
            const offset: i32 = @as(i32, @intCast(i)) * std.math.sign(range);
            const slot_index: SlotIndex = @fromBackingInt(@intCast(@backingInt(from) + offset));
            const slot = menu.slots[@backingInt(slot_index)];

            if (slot.backer.stacks[slot.index_into_backer] == null and menu.isItemAllowed(slot_index, stack.*)) {
                var deposited = (try Item.Stack.dupe(allocator, stack.*)).?;
                deposited.size = @min(deposited.size, menu.maxStackSize(slot_index, deposited.item), deposited.item.maxStackSize());
                stack.size -= deposited.size;
                slot.backer.stacks[slot.index_into_backer] = deposited;
                if (stack.size == 0) return;
            }
        }
    }

    /// TODO: implement menu-specific logic
    fn canDragOverSlot(menu: *const Menu, slot_index: SlotIndex, stack: Item.Stack) bool {
        if (menu.getSlot(slot_index)) |existing_item| {
            return existing_item.canMerge(stack) and menu.isItemAllowed(slot_index, stack);
        }
        return menu.isItemAllowed(slot_index, stack);
    }

    pub const WireFormat = struct {
        slot_id: i16,
        click_data: i8,
        action: i8,

        /// Converts a click action into the parts of a `menu_click_slot` packet.
        pub fn convert(action: Action, menu: *const Menu) Action.WireFormat {
            const action_id: i8 = @backingInt(action);
            const slot_id: i16 = switch (action) {
                .click => |click| if (click.maybe_slot_index) |slot_index| @backingInt(slot_index) else -999,
                .quick_move => |quick_move| @backingInt(quick_move.slot_index),
                .hotbar_swap => |hotbar_swap| @backingInt(hotbar_swap.slot_index),
                .clone => |clone| @backingInt(clone.slot_index),
                .throw => |throw| @backingInt(throw.slot_index),
                .drag => |drag| switch (drag) {
                    .begin => -999,
                    .add_slot => |slot_index| @backingInt(slot_index),
                    .finish => -999,
                },
                .collect => |collect| @backingInt(collect.slot_index),
            };
            const click_data: i8 = switch (action) {
                .click => |click| @backingInt(click.count),
                .quick_move => 0,
                .hotbar_swap => |hotbar_swap| hotbar_swap.hotbar_slot,
                .clone => 0,
                .throw => |throw| @backingInt(throw.count),
                .drag => |drag| blk: {
                    const drag_mode = switch (drag) {
                        .begin => |mode| mode,
                        else => if (menu.drag_state == .dragging) menu.drag_state.dragging.mode else .split,
                    };
                    const drag_stage: Action.Drag.Stage = drag;
                    break :blk @backingInt(drag_mode) << 2 | @backingInt(drag_stage);
                },
                .collect => 0,
            };

            return .{
                .action = action_id,
                .click_data = click_data,
                .slot_id = slot_id,
            };
        }

        test convert {
            const slots: [0]Slot = .{};
            const menu: Menu = .{ .network_id = 0, .slots = &slots, .kind = .{ .player = .{ .crafting_inventory = undefined, .crafting_result_inventory = undefined } }, .drag_state = .{ .dragging = .{ .mode = .single } } };

            const slot: SlotIndex = @fromBackingInt(5);

            const Case = struct {
                action: Action,
                expected: Action.WireFormat,
            };
            const cases: []const Case = &.{
                .{
                    .action = .{ .click = .{ .maybe_slot_index = slot, .count = .all } },
                    .expected = .{ .slot_id = 5, .click_data = 0, .action = 0 },
                },
                .{
                    .action = .{ .click = .{ .maybe_slot_index = slot, .count = .one_or_half } },
                    .expected = .{ .slot_id = 5, .click_data = 1, .action = 0 },
                },
                .{
                    .action = .{ .click = .{ .maybe_slot_index = null, .count = .one_or_half } },
                    .expected = .{ .slot_id = -999, .click_data = 1, .action = 0 },
                },
                .{
                    .action = .{ .quick_move = .{ .slot_index = slot } },
                    .expected = .{ .slot_id = 5, .click_data = 0, .action = 1 },
                },
                .{
                    .action = .{ .hotbar_swap = .{ .slot_index = slot, .hotbar_slot = 3 } },
                    .expected = .{ .slot_id = 5, .click_data = 3, .action = 2 },
                },
                .{
                    .action = .{ .clone = .{ .slot_index = slot } },
                    .expected = .{ .slot_id = 5, .click_data = 0, .action = 3 },
                },
                .{
                    .action = .{ .throw = .{ .slot_index = slot, .count = .all } },
                    .expected = .{ .slot_id = 5, .click_data = 1, .action = 4 },
                },
                .{
                    .action = .{ .collect = .{ .slot_index = slot } },
                    .expected = .{ .slot_id = 5, .click_data = 0, .action = 6 },
                },
                .{
                    .action = .{ .drag = .{ .begin = .split } },
                    .expected = .{ .slot_id = -999, .click_data = 0, .action = 5 },
                },
                .{
                    .action = .{ .drag = .{ .add_slot = slot } },
                    .expected = .{ .slot_id = 5, .click_data = 1 | (1 << 2), .action = 5 },
                },
                .{
                    .action = .{ .drag = .finish },
                    .expected = .{ .slot_id = -999, .click_data = 2 | (1 << 2), .action = 5 },
                },
            };
            for (cases) |case| try std.testing.expectEqual(case.expected, Action.WireFormat.convert(case.action, &menu));
        }
    };
};

pub fn nextTransactionId(self: *@This()) i16 {
    self.next_transaction_id += 1;
    return self.next_transaction_id;
}

pub fn setSlot(self: *@This(), allocator: std.mem.Allocator, slot_index: SlotIndex, new_item_stack: ?Item.Stack) void {
    const slot = self.slots[@backingInt(slot_index)];

    // free old stack, if present
    Item.Stack.deinit(allocator, &slot.backer.stacks[slot.index_into_backer]);

    slot.backer.stacks[slot.index_into_backer] = new_item_stack;
}

pub fn getSlot(self: *const @This(), slot_index: SlotIndex) ?Item.Stack {
    const slot = self.slots[@backingInt(slot_index)];

    return slot.backer.stacks[slot.index_into_backer];
}

pub fn clearSlot(self: *@This(), allocator: std.mem.Allocator, slot_index: SlotIndex) void {
    self.setSlot(allocator, slot_index, null);
}

pub fn getSlotPtr(self: *@This(), slot_index: SlotIndex) *?Item.Stack {
    const slot = self.slots[@backingInt(slot_index)];

    return &slot.backer.stacks[slot.index_into_backer];
}

pub fn canPickUp(self: *const @This(), slot_index: SlotIndex, player: *const Entity.LocalPlayer) bool {
    const slot = self.slots[@backingInt(slot_index)];
    return switch (self.kind) {
        .anvil => |anvil| switch (slot.role) {
            .anvil_result => (player.abilities.creative_mode or player.xp_level >= anvil.repair_cost) and
                anvil.repair_cost > 0 and
                self.getSlot(slot_index) != null,
            else => true,
        },
        else => true,
    };
}

pub fn isItemAllowed(self: *const @This(), slot_index: SlotIndex, stack: Item.Stack) bool {
    const slot = self.slots[@backingInt(slot_index)];
    if (!slot.role.isItemAllowed(stack)) return false;
    return switch (self.kind) {
        .horse => |horse| switch (slot.role) {
            .horse_saddle => self.getSlot(slot_index) == null,
            .horse_armor => horse.can_have_armor,
            else => true,
        },
        else => true,
    };
}

pub fn maxStackSize(self: *const @This(), slot_index: SlotIndex, item: Item) i32 {
    return self.slots[@backingInt(slot_index)].role.maxStackSize(item);
}

pub fn canRemoveForPickupAll(self: *const @This(), item: ?Item.Stack, slot_index: SlotIndex) bool {
    _ = item;
    const slot = self.slots[@backingInt(slot_index)];
    return switch (self.kind) {
        .player => |player| slot.backer != player.crafting_result_inventory,
        .crafting_table => |table| slot.backer != table.result_inventory,
        else => true,
    };
}

pub fn setData(self: *@This(), data_id: i32, value: i32) void {
    switch (self.kind) {
        .anvil => |*anvil| if (data_id == 0) {
            anvil.repair_cost = value;
        },
        .enchanting_table => |*enchanting| {
            if (data_id >= 0 and data_id <= 2) {
                enchanting.costs[@intCast(data_id)] = value;
            } else if (data_id == 3) {
                enchanting.seed = value;
            } else if (data_id >= 4 and data_id <= 6) {
                enchanting.clues[@intCast(data_id - 4)] = value;
            }
        },
        .furnace => |*furnace| switch (data_id) {
            0 => furnace.fuel_time = value,
            1 => furnace.total_fuel_time = value,
            2 => furnace.cook_time = value,
            3 => furnace.total_cook_time = value,
            else => {},
        },
        .brewing_stand => |*brewing| if (data_id == 0) {
            brewing.timer = value;
        },
        else => {},
    }
}

/// Consumes the inputs behind a result slot when its output is taken
pub fn onItemRemoved(self: *@This(), allocator: std.mem.Allocator, world: *World, slot_index: SlotIndex) void {
    const slot = self.slots[@backingInt(slot_index)];
    switch (slot.role) {
        .crafting_result => switch (self.kind) {
            .player => |player| consumeCraftingGrid(allocator, world, player.crafting_inventory),
            .crafting_table => |table| consumeCraftingGrid(allocator, world, table.crafting_inventory),
            else => {},
        },
        .furnace_result => {},
        .anvil_result => switch (self.kind) {
            .anvil => |*anvil| {
                self.clearSlot(allocator, @fromBackingInt(0));
                if (anvil.min_repair_item_count > 0) {
                    const second_index: SlotIndex = @fromBackingInt(1);
                    if (self.getSlot(second_index)) |second| {
                        if (second.size > anvil.min_repair_item_count) {
                            self.getSlotPtr(second_index).*.?.size -= anvil.min_repair_item_count;
                        } else {
                            self.clearSlot(allocator, second_index);
                        }
                    }
                } else {
                    self.clearSlot(allocator, @fromBackingInt(1));
                }
                anvil.repair_cost = 0;
            },
            else => {},
        },
        .trade_result => switch (self.kind) {
            .villager => |*villager| {
                if (villager.offer) |offer| {
                    if (acceptTradePayment(self, offer, 0, 1) or acceptTradePayment(self, offer, 1, 0)) {
                        for (0..2) |i| {
                            const input_index: SlotIndex = @fromBackingInt(@intCast(i));
                            if (self.getSlot(input_index)) |stack| {
                                if (stack.size <= 0) self.clearSlot(allocator, input_index);
                            }
                        }
                    }
                } else {
                    consumeOne(self, allocator, 0);
                    consumeOne(self, allocator, 1);
                }
            },
            else => {},
        },
        else => {},
    }
}

fn consumeCraftingGrid(allocator: std.mem.Allocator, world: *World, grid: *Inventory) void {
    for (grid.stacks) |*grid_stack| {
        if (grid_stack.* == null) continue;
        const stack = &grid_stack.*.?;
        const stack_item = stack.item;
        const remainder: ?Item = switch (stack_item) {
            .water_bucket, .lava_bucket, .milk_bucket => .bucket,
            else => null,
        };
        if (stack.size > 1) {
            stack.size -= 1;
            // Add the remainder to the player inventory if the
            // grid slot is still occupied.
            if (remainder) |item| {
                for (world.main_inventory.stacks[0..36]) |*target| {
                    if (target.* == null) {
                        target.* = .{ .nbt = null, .item = item, .size = 1, .metadata = 0 };
                        break;
                    }
                }
            }
        } else {
            Item.Stack.deinit(allocator, grid_stack);
            grid_stack.* = null;
            if (remainder) |item| {
                grid_stack.* = .{ .nbt = null, .item = item, .size = 1, .metadata = 0 };
            }
        }
    }
}

fn acceptTradePayment(menu: *@This(), offer: Kind.Villager.TradeOffer, primary_slot: usize, secondary_slot: usize) bool {
    const primary_index: SlotIndex = @fromBackingInt(@intCast(primary_slot));
    const secondary_index: SlotIndex = @fromBackingInt(@intCast(secondary_slot));
    const primary_ptr = menu.getSlotPtr(primary_index);
    const primary = primary_ptr.* orelse return false;
    if (primary.item != offer.primary_item) return false;

    if (offer.secondary_item) |secondary_item| {
        const secondary_ptr = menu.getSlotPtr(secondary_index);
        const secondary = secondary_ptr.* orelse return false;
        if (secondary.item != secondary_item) return false;
        primary_ptr.*.?.size -= offer.primary_count;
        secondary_ptr.*.?.size -= offer.secondary_count;
        return true;
    }

    if (menu.getSlotPtr(secondary_index).* != null) return false;
    primary_ptr.*.?.size -= offer.primary_count;
    return true;
}

fn consumeOne(menu: *@This(), allocator: std.mem.Allocator, slot_index: usize) void {
    const target = menu.getSlotPtr(@fromBackingInt(@intCast(slot_index)));
    if (target.* == null) return;
    const stack = &target.*.?;
    if (stack.size > 1) {
        stack.size -= 1;
    } else {
        Item.Stack.deinit(allocator, target);
        target.* = null;
    }
}

pub const init = struct {
    pub fn player(
        allocator: std.mem.Allocator,
        main_inventory: *Inventory,
        crafting_inventory: *Inventory,
        crafting_result_inventory: *Inventory,
    ) !Menu {
        var slots: std.ArrayList(Slot) = try .initCapacity(
            allocator,
            main_inventory.stacks.len + crafting_inventory.stacks.len + crafting_result_inventory.stacks.len,
        );

        // crafting result
        slots.appendAssumeCapacity(.{
            .backer = crafting_result_inventory,
            .role = .crafting_result,
            .index_into_backer = 0,
        });
        // 2x2 crafting
        for (0..4) |i| {
            slots.appendAssumeCapacity(.{
                .backer = crafting_inventory,
                .role = .generic,
                .index_into_backer = @intCast(i),
            });
        }
        // armor
        for (0..4, std.enums.values(ArmorType)) |i, armor| {
            slots.appendAssumeCapacity(.{
                .backer = main_inventory,
                .role = .{ .armor = armor },
                .index_into_backer = @intCast(main_inventory.stacks.len - 1 - i),
            });
        }
        appendPlayerSlots(&slots, main_inventory);

        return .{
            .kind = .{ .player = .{
                .crafting_inventory = crafting_inventory,
                .crafting_result_inventory = crafting_result_inventory,
            } },
            .network_id = 0,
            .slots = slots.toOwnedSliceAssert(),
        };
    }

    pub fn chest(allocator: std.mem.Allocator, network_id: u8, player_inventory: *Inventory, slot_count: usize) !Menu {
        var owned: std.ArrayList(*Inventory) = .empty;
        const chest_inventory = try ownedInventory(allocator, &owned, .chest, slot_count);
        const rows = @divFloor(slot_count, 9);
        var slots: std.ArrayList(Slot) = try .initCapacity(allocator, rows * 9 + 36);

        for (0..rows) |row| {
            for (0..9) |col| {
                slots.appendAssumeCapacity(.{
                    .role = .generic,
                    .backer = chest_inventory,
                    .index_into_backer = @intCast(row * 9 + col),
                });
            }
        }
        appendPlayerSlots(&slots, player_inventory);

        return .{
            .network_id = network_id,
            .slots = slots.toOwnedSliceAssert(),
            .owned_inventories = try owned.toOwnedSlice(allocator),
            .kind = .{ .chest = .{ .inventory = chest_inventory, .rows = rows } },
        };
    }

    pub fn hopper(allocator: std.mem.Allocator, network_id: u8, player_inventory: *Inventory, slot_count: usize) !Menu {
        var owned: std.ArrayList(*Inventory) = .empty;
        const hopper_inventory = try ownedInventory(allocator, &owned, .hopper, slot_count);
        var slots: std.ArrayList(Slot) = try .initCapacity(allocator, slot_count + 36);

        for (0..slot_count) |i| {
            slots.appendAssumeCapacity(.{
                .role = .generic,
                .backer = hopper_inventory,
                .index_into_backer = @intCast(i),
            });
        }
        appendPlayerSlots(&slots, player_inventory);

        return .{
            .network_id = network_id,
            .slots = slots.toOwnedSliceAssert(),
            .owned_inventories = try owned.toOwnedSlice(allocator),
            .kind = .{ .hopper = .{ .inventory = hopper_inventory, .slot_count = slot_count } },
        };
    }

    pub fn dispenser(allocator: std.mem.Allocator, network_id: u8, player_inventory: *Inventory, slot_count: usize) !Menu {
        var owned: std.ArrayList(*Inventory) = .empty;
        const dispenser_inventory = try ownedInventory(allocator, &owned, .dispenser, @max(slot_count, 9));
        var slots: std.ArrayList(Slot) = try .initCapacity(allocator, 9 + 36);

        for (0..3) |row| {
            for (0..3) |col| {
                slots.appendAssumeCapacity(.{
                    .role = .generic,
                    .backer = dispenser_inventory,
                    .index_into_backer = @intCast(row * 3 + col),
                });
            }
        }
        appendPlayerSlots(&slots, player_inventory);

        return .{
            .network_id = network_id,
            .slots = slots.toOwnedSliceAssert(),
            .owned_inventories = try owned.toOwnedSlice(allocator),
            .kind = .{ .dispenser = .{ .inventory = dispenser_inventory } },
        };
    }

    pub fn craftingTable(allocator: std.mem.Allocator, network_id: u8, player_inventory: *Inventory) !Menu {
        var owned: std.ArrayList(*Inventory) = .empty;
        const grid = try ownedInventory(allocator, &owned, .crafting_table, 9);
        const result = try ownedInventory(allocator, &owned, .crafting_result, 1);

        var slots: std.ArrayList(Slot) = try .initCapacity(allocator, 46);
        slots.appendAssumeCapacity(.{ .role = .crafting_result, .backer = result, .index_into_backer = 0 });
        for (0..9) |i| slots.appendAssumeCapacity(.{ .role = .generic, .backer = grid, .index_into_backer = @intCast(i) });
        appendPlayerSlots(&slots, player_inventory);
        return .{
            .kind = .{ .crafting_table = .{ .crafting_inventory = grid, .result_inventory = result } },
            .network_id = network_id,
            .slots = slots.toOwnedSliceAssert(),
            .owned_inventories = try owned.toOwnedSlice(allocator),
        };
    }

    pub fn furnace(allocator: std.mem.Allocator, network_id: u8, player_inventory: *Inventory) !Menu {
        var owned: std.ArrayList(*Inventory) = .empty;
        const inventory = try ownedInventory(allocator, &owned, .furnace, 3);

        var slots: std.ArrayList(Slot) = try .initCapacity(allocator, 39);
        slots.appendAssumeCapacity(.{ .role = .furnace_input, .backer = inventory, .index_into_backer = 0 });
        slots.appendAssumeCapacity(.{ .role = .furnace_fuel, .backer = inventory, .index_into_backer = 1 });
        slots.appendAssumeCapacity(.{ .role = .furnace_result, .backer = inventory, .index_into_backer = 2 });
        appendPlayerSlots(&slots, player_inventory);
        return .{
            .kind = .{ .furnace = .{ .inventory = inventory } },
            .network_id = network_id,
            .slots = slots.toOwnedSliceAssert(),
            .owned_inventories = try owned.toOwnedSlice(allocator),
        };
    }

    pub fn anvil(allocator: std.mem.Allocator, network_id: u8, player_inventory: *Inventory) !Menu {
        var owned: std.ArrayList(*Inventory) = .empty;
        const repair_inventory = try ownedInventory(allocator, &owned, .anvil, 2);
        const result_inventory = try ownedInventory(allocator, &owned, .anvil, 1);

        var slots: std.ArrayList(Slot) = try .initCapacity(allocator, 39);
        slots.appendAssumeCapacity(.{ .role = .anvil_input, .backer = repair_inventory, .index_into_backer = 0 });
        slots.appendAssumeCapacity(.{ .role = .anvil_input, .backer = repair_inventory, .index_into_backer = 1 });
        slots.appendAssumeCapacity(.{ .role = .anvil_result, .backer = result_inventory, .index_into_backer = 0 });
        appendPlayerSlots(&slots, player_inventory);
        return .{
            .kind = .{ .anvil = .{
                .repair_inventory = repair_inventory,
                .result_inventory = result_inventory,
            } },
            .network_id = network_id,
            .slots = slots.toOwnedSliceAssert(),
            .owned_inventories = try owned.toOwnedSlice(allocator),
        };
    }

    pub fn enchanting(allocator: std.mem.Allocator, network_id: u8, player_inventory: *Inventory) !Menu {
        var owned: std.ArrayList(*Inventory) = .empty;
        const inventory = try ownedInventory(allocator, &owned, .enchanting, 2);

        var slots: std.ArrayList(Slot) = try .initCapacity(allocator, 38);
        slots.appendAssumeCapacity(.{ .role = .enchanting_item, .backer = inventory, .index_into_backer = 0 });
        slots.appendAssumeCapacity(.{ .role = .enchanting_lapis, .backer = inventory, .index_into_backer = 1 });
        appendPlayerSlots(&slots, player_inventory);
        return .{
            .kind = .{ .enchanting_table = .{ .inventory = inventory } },
            .network_id = network_id,
            .slots = slots.toOwnedSliceAssert(),
            .owned_inventories = try owned.toOwnedSlice(allocator),
        };
    }

    pub fn brewing(allocator: std.mem.Allocator, network_id: u8, player_inventory: *Inventory) !Menu {
        var owned: std.ArrayList(*Inventory) = .empty;
        const inventory = try ownedInventory(allocator, &owned, .brewing_stand, 4);

        var slots: std.ArrayList(Slot) = try .initCapacity(allocator, 40);
        for (0..3) |i| slots.appendAssumeCapacity(.{ .role = .brewing_potion, .backer = inventory, .index_into_backer = @intCast(i) });
        slots.appendAssumeCapacity(.{ .role = .brewing_ingredient, .backer = inventory, .index_into_backer = 3 });
        appendPlayerSlots(&slots, player_inventory);
        return .{
            .kind = .{ .brewing_stand = .{ .inventory = inventory } },
            .network_id = network_id,
            .slots = slots.toOwnedSliceAssert(),
            .owned_inventories = try owned.toOwnedSlice(allocator),
        };
    }

    pub fn beacon(allocator: std.mem.Allocator, network_id: u8, player_inventory: *Inventory) !Menu {
        var owned: std.ArrayList(*Inventory) = .empty;
        const inventory = try ownedInventory(allocator, &owned, .beacon, 1);

        var slots: std.ArrayList(Slot) = try .initCapacity(allocator, 37);
        slots.appendAssumeCapacity(.{ .role = .beacon_payment, .backer = inventory, .index_into_backer = 0 });
        appendPlayerSlots(&slots, player_inventory);
        return .{
            .kind = .{ .beacon = .{ .inventory = inventory } },
            .network_id = network_id,
            .slots = slots.toOwnedSliceAssert(),
            .owned_inventories = try owned.toOwnedSlice(allocator),
        };
    }

    pub fn horse(
        allocator: std.mem.Allocator,
        network_id: u8,
        player_inventory: *Inventory,
        rows: usize,
        horse_network_id: ?i32,
    ) !Menu {
        var owned: std.ArrayList(*Inventory) = .empty;
        const inventory = try ownedInventory(allocator, &owned, .horse, 2 + rows * 5);

        var slots: std.ArrayList(Slot) = try .initCapacity(allocator, 2 + rows * 5 + 36);
        slots.appendAssumeCapacity(.{ .role = .horse_saddle, .backer = inventory, .index_into_backer = 0 });
        slots.appendAssumeCapacity(.{ .role = .horse_armor, .backer = inventory, .index_into_backer = 1 });
        for (0..rows * 5) |i| slots.appendAssumeCapacity(.{ .role = .generic, .backer = inventory, .index_into_backer = @intCast(i + 2) });
        appendPlayerSlots(&slots, player_inventory);
        return .{
            .kind = .{ .horse = .{
                .inventory = inventory,
                .horse_network_id = horse_network_id,
                .rows = rows,
            } },
            .network_id = network_id,
            .slots = slots.toOwnedSliceAssert(),
            .owned_inventories = try owned.toOwnedSlice(allocator),
        };
    }

    pub fn trader(allocator: std.mem.Allocator, network_id: u8, player_inventory: *Inventory) !Menu {
        var owned: std.ArrayList(*Inventory) = .empty;
        const inventory = try ownedInventory(allocator, &owned, .villager, 3);

        var slots: std.ArrayList(Slot) = try .initCapacity(allocator, 39);
        slots.appendAssumeCapacity(.{ .role = .generic, .backer = inventory, .index_into_backer = 0 });
        slots.appendAssumeCapacity(.{ .role = .generic, .backer = inventory, .index_into_backer = 1 });
        slots.appendAssumeCapacity(.{ .role = .trade_result, .backer = inventory, .index_into_backer = 2 });
        appendPlayerSlots(&slots, player_inventory);
        return .{
            .kind = .{ .villager = .{ .inventory = inventory } },
            .network_id = network_id,
            .slots = slots.toOwnedSliceAssert(),
            .owned_inventories = try owned.toOwnedSlice(allocator),
        };
    }

    pub fn creative(allocator: std.mem.Allocator, player_inventory: *Inventory) !Menu {
        var owned: std.ArrayList(*Inventory) = .empty;
        const grid = try ownedInventory(allocator, &owned, .creative, 45);

        // Until a creative tab/item-list UI exists, expose the first items by id so
        // the creative inventory is at least usable for acquiring items.
        const item_info = @typeInfo(Item).@"enum";
        inline for (0..@min(45, item_info.field_names.len)) |i| {
            grid.stacks[i] = .{
                .nbt = null,
                .item = @fromBackingInt(@intCast(item_info.field_values[i])),
                .size = 1,
                .metadata = 0,
            };
        }
        var slots: std.ArrayList(Slot) = try .initCapacity(allocator, 54);
        for (0..45) |i| slots.appendAssumeCapacity(.{ .role = .creative_inventory, .backer = grid, .index_into_backer = @intCast(i) });
        for (0..9) |i| slots.appendAssumeCapacity(.{ .role = .generic, .backer = player_inventory, .index_into_backer = @intCast(i) });
        return .{
            .kind = .{ .creative_inventory = .{} },
            .network_id = 0,
            .slots = slots.toOwnedSliceAssert(),
            .owned_inventories = try owned.toOwnedSlice(allocator),
        };
    }

    fn ownedInventory(allocator: std.mem.Allocator, owned: *std.ArrayList(*Inventory), @"type": Inventory.Type, count: usize) !*Inventory {
        const inventory: *Inventory = try .init(allocator, @"type", count);
        try owned.append(allocator, inventory);
        return inventory;
    }

    fn appendPlayerSlots(slots: *std.ArrayList(Slot), player_inventory: *Inventory) void {
        std.debug.assert(player_inventory.type == .player);
        // main 3 rows
        for (1..4) |row| {
            for (0..9) |col| {
                slots.appendAssumeCapacity(.{
                    .role = .generic,
                    .backer = player_inventory,
                    .index_into_backer = @intCast(row * 9 + col),
                });
            }
        }
        // hotbar
        for (0..9) |col| {
            slots.appendAssumeCapacity(.{
                .role = .generic,
                .backer = player_inventory,
                .index_into_backer = @intCast(col),
            });
        }
    }
};

pub fn canClickEnchantButton(self: *const @This(), player: *const Entity.LocalPlayer, button: usize) bool {
    const enchanting = switch (self.kind) {
        .enchanting_table => |state| state,
        else => return false,
    };
    const item = self.getSlot(@fromBackingInt(0));
    const lapis = self.getSlot(@fromBackingInt(1));
    const needed_lapis: i32 = @intCast(button + 1);
    if ((lapis == null or lapis.?.size < needed_lapis) and !player.abilities.creative_mode) return false;
    const cost = enchanting.costs[button];
    return cost > 0 and item != null and
        ((player.xp_level >= needed_lapis and player.xp_level >= cost) or player.abilities.creative_mode);
}

pub fn deinit(self: *@This(), allocator: std.mem.Allocator) void {
    for (self.owned_inventories) |inventory| inventory.deinit(allocator);
    allocator.free(self.owned_inventories);
    allocator.free(self.slots);
}

test {
    _ = Action.WireFormat;
    _ = Slot.Role;
}

test init {
    const gpa = std.testing.allocator;
    var player: *Inventory = try .init(gpa, .player, 40);
    defer player.deinit(gpa);

    const Layout = struct {
        menu: Menu,
        expected_slots: usize,
        expected_owned: usize,
    };
    const layouts: []const Layout = &.{
        .{ .menu = try init.craftingTable(gpa, 1, player), .expected_slots = 46, .expected_owned = 2 },
        .{ .menu = try init.furnace(gpa, 2, player), .expected_slots = 39, .expected_owned = 1 },
        .{ .menu = try init.anvil(gpa, 3, player), .expected_slots = 39, .expected_owned = 2 },
        .{ .menu = try init.enchanting(gpa, 4, player), .expected_slots = 38, .expected_owned = 1 },
        .{ .menu = try init.brewing(gpa, 5, player), .expected_slots = 40, .expected_owned = 1 },
        .{ .menu = try init.beacon(gpa, 6, player), .expected_slots = 37, .expected_owned = 1 },
        .{ .menu = try init.horse(gpa, 7, player, 3, null), .expected_slots = 53, .expected_owned = 1 },
        .{ .menu = try init.trader(gpa, 8, player), .expected_slots = 39, .expected_owned = 1 },
        .{ .menu = try init.chest(gpa, 9, player, 27), .expected_slots = 63, .expected_owned = 1 },
        .{ .menu = try init.hopper(gpa, 10, player, 5), .expected_slots = 41, .expected_owned = 1 },
        .{ .menu = try init.dispenser(gpa, 11, player, 9), .expected_slots = 45, .expected_owned = 1 },
        .{ .menu = try init.creative(gpa, player), .expected_slots = 54, .expected_owned = 1 },
    };
    for (layouts) |layout| {
        var menu = layout.menu;
        defer menu.deinit(gpa);
        try std.testing.expectEqual(layout.expected_slots, menu.slots.len);
        try std.testing.expectEqual(layout.expected_owned, menu.owned_inventories.len);

        if (menu.kind == .creative_inventory) continue;

        // last 36 slots must be the player's main inventory
        for (menu.slots[menu.slots.len - 36 ..]) |slot| {
            try std.testing.expect(slot.backer == player);
            try std.testing.expect(slot.role == .generic);
        }
    }
}

const std = @import("std");

const main = @import("main");

const Menu = @This();
const Entity = main.Entity;
const Inventory = main.Inventory;
const Item = main.Item;
const World = main.World;
