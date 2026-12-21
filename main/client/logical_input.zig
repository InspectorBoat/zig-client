pub const ButtonAction = enum { press, release };
pub const KeyAction = enum { press, release };

pub const Key = enum {
    close_screen,
    open_screen,
    exit_application,
    move_forward,
    move_left,
    move_back,
    move_right,
    jump,
    sneak,
    sprint,
    drop,
    hotbar_1,
    hotbar_2,
    hotbar_3,
    hotbar_4,
    hotbar_5,
    hotbar_6,
    hotbar_7,
    hotbar_8,
    hotbar_9,
    delete_text,
    previous_sign_line,
    next_sign_line,
};

pub const PointerTarget = union(enum) {
    slot: Menu.SlotIndex,
    background,
    outside,
};

pub const ScreenMouseButton = struct {
    target: PointerTarget,
    button: World.Screen.MouseButton,
    action: ButtonAction,
    shift: bool,
    time: f64,
};

pub const KeyEvent = struct {
    key: Key,
    action: KeyAction,
    shift: bool = false,
    control: bool = false,
    hovered_slot: ?Menu.SlotIndex = null,
};

const main = @import("main");

const Menu = main.Menu;
const World = main.World;
