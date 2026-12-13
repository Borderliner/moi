// No test accesses a physical controller.
static SDL_JoystickID virtual_id;
static SDL_Joystick *virtual_pad;
static bool SDLCALL test_rumble(void *data, Uint16 low, Uint16 high) {
    (void)data;
    return high > low;
}
static Uint32 moi_test_attach(void) {
    SDL_SetHint(SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS, "1");
    if (!SDL_InitSubSystem(SDL_INIT_GAMEPAD)) return 0;
    SDL_VirtualJoystickDesc desc;
    SDL_INIT_INTERFACE(&desc);
    desc.type = SDL_JOYSTICK_TYPE_GAMEPAD;
    desc.naxes = SDL_GAMEPAD_AXIS_COUNT;
    desc.nbuttons = SDL_GAMEPAD_BUTTON_COUNT;
    desc.name = "moi virtual controller";
    desc.Rumble = test_rumble;
    virtual_id = SDL_AttachVirtualJoystick(&desc);
    if (!virtual_id) return 0;
    virtual_pad = SDL_OpenJoystick(virtual_id);
    return virtual_pad ? virtual_id : 0;
}
static int moi_test_input(void) {
    if (!SDL_SetJoystickVirtualButton(virtual_pad, SDL_GAMEPAD_BUTTON_SOUTH, true) ||
        !SDL_SetJoystickVirtualAxis(virtual_pad, SDL_GAMEPAD_AXIS_LEFTX, -16384)) return 0;
    SDL_UpdateJoysticks();
    return 1;
}
static void moi_test_detach(void) {
    SDL_CloseJoystick(virtual_pad);
    SDL_DetachVirtualJoystick(virtual_id);
    SDL_UpdateJoysticks();
    SDL_QuitSubSystem(SDL_INIT_GAMEPAD);
}
