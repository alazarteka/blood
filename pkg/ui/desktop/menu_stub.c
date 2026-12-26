#include "desktop_abi.h"

int32_t blood_ui_desktop_menu_open(void) { return BLOOD_DESKTOP_ERR_UNSUPPORTED; }
void blood_ui_desktop_menu_insert(
    uint32_t group, const uint8_t *name, uint64_t name_len,
    const uint8_t *title, uint64_t title_len, const uint8_t *key, uint64_t key_len,
    uint32_t shift, uint32_t id
) {
    (void)group; (void)name; (void)name_len; (void)title; (void)title_len;
    (void)key; (void)key_len; (void)shift; (void)id;
}
void blood_ui_desktop_menu_update(uint32_t id, uint32_t document, uint32_t settings, uint32_t checked) {
    (void)id; (void)document; (void)settings; (void)checked;
}
int64_t blood_ui_desktop_menu_read(void) { return -1; }
int32_t blood_ui_desktop_menu_wake(void) { return 0; }
