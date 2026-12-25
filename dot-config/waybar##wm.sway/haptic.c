/* SPDX-License-Identifier: MIT */
/* Copyright David Kristiansen */

/*
 * haptic.c — waybar cffi module that reports hover and click to haptic.py.
 *
 * Waybar has no command for a hover event. This module watches the events of
 * all widgets in the process and starts one of these commands:
 *
 *     haptic.py hover    the pointer enters a module, workspace, or tray icon
 *     haptic.py click    a mouse button goes down on one of them
 *
 * The module shows nothing. haptic.py does all device I/O in its own process,
 * because a mouse that sleeps would block the bar.
 *
 * Run haptic-build.sh to compile this file. Waybar logs a warning and
 * continues without the module when the compiled file does not exist.
 */

#include <gtk/gtk.h>
#include <stddef.h>

/* The waybar cffi ABI, version 2. See waybar-cffi(5). */
typedef struct wbcffi_module wbcffi_module;

typedef struct {
    wbcffi_module *obj;
    const char *waybar_version;
    GtkContainer *(*get_root_widget)(wbcffi_module *);
    void (*queue_update)(wbcffi_module *);
} wbcffi_init_info;

typedef struct {
    const char *key;
    const char *value;
} wbcffi_config_entry;

const size_t wbcffi_version = 2;

/* A fast sweep across the bar must not start a process for each module. */
#define HOVER_INTERVAL_US (60 * 1000)

/* Waybar makes one instance for each output, but the hooks see the events of
 * the full process. All instances share one set of hooks. */
static int instances;
static guint enter_signal, press_signal, scroll_signal;
static gulong enter_hook, press_hook;
static gint64 last_hover;

static void play(const char *event)
{
    char *script = g_build_filename(g_get_user_config_dir(), "waybar", "haptic.py", NULL);
    char *argv[] = {script, (char *)event, NULL};

    /* The pulse is optional, so a failure to start the script is not an error. */
    g_spawn_async(NULL, argv, NULL, G_SPAWN_STDOUT_TO_DEV_NULL | G_SPAWN_STDERR_TO_DEV_NULL,
                  NULL, NULL, NULL, NULL);
    g_free(script);
}

static void find_target(GtkWidget *widget, gpointer found)
{
    if (GTK_IS_EVENT_BOX(widget) || GTK_IS_BUTTON(widget))
        *(gboolean *)found = TRUE;
    else if (GTK_IS_CONTAINER(widget))
        gtk_container_forall(GTK_CONTAINER(widget), find_target, found);
}

/* Tell if the widget is one item that reacts to the mouse. A group, the
 * workspace list, and the tray hold such items, but are not items. */
static gboolean is_target(GtkWidget *widget)
{
    gboolean nested = FALSE;

    if (GTK_IS_BUTTON(widget))
        return TRUE;
    if (!GTK_IS_EVENT_BOX(widget))
        return FALSE;
    gtk_container_forall(GTK_CONTAINER(widget), find_target, &nested);
    if (nested)
        return FALSE;
    /* Waybar connects these handlers only to a module that has an action. */
    return g_signal_has_handler_pending(widget, press_signal, 0, TRUE) ||
           g_signal_has_handler_pending(widget, scroll_signal, 0, TRUE);
}

static gboolean on_enter(GSignalInvocationHint *hint, guint n, const GValue *args, gpointer data)
{
    GtkWidget *widget = g_value_get_object(&args[0]);
    const GdkEventCrossing *event = g_value_get_boxed(&args[1]);
    gint64 now = g_get_monotonic_time();

    (void)hint, (void)n, (void)data;
    /* Other details mean that the pointer passes through the widget to a
     * child, or comes back from one. */
    if (event->mode == GDK_CROSSING_NORMAL &&
        (event->detail == GDK_NOTIFY_ANCESTOR || event->detail == GDK_NOTIFY_NONLINEAR) &&
        now - last_hover >= HOVER_INTERVAL_US && is_target(widget)) {
        last_hover = now;
        play("hover");
    }
    return TRUE; /* Keep the hook. */
}

static gboolean on_press(GSignalInvocationHint *hint, guint n, const GValue *args, gpointer data)
{
    GtkWidget *widget = g_value_get_object(&args[0]);
    const GdkEventButton *event = g_value_get_boxed(&args[1]);

    (void)hint, (void)n, (void)data;
    /* GTK also sends a separate event type for a double click. */
    if (event->type == GDK_BUTTON_PRESS && is_target(widget))
        play("click");
    return TRUE; /* Keep the hook. */
}

void *wbcffi_init(const wbcffi_init_info *info, const wbcffi_config_entry *entries, size_t len)
{
    GtkWidget *root = GTK_WIDGET(info->get_root_widget(info->obj));

    (void)entries, (void)len;
    /* A visible empty module would add a gap to the bar. */
    gtk_widget_set_no_show_all(root, TRUE);
    gtk_widget_hide(root);

    if (instances++ == 0) {
        enter_signal = g_signal_lookup("enter-notify-event", GTK_TYPE_WIDGET);
        press_signal = g_signal_lookup("button-press-event", GTK_TYPE_WIDGET);
        scroll_signal = g_signal_lookup("scroll-event", GTK_TYPE_WIDGET);
        enter_hook = g_signal_add_emission_hook(enter_signal, 0, on_enter, NULL, NULL);
        press_hook = g_signal_add_emission_hook(press_signal, 0, on_press, NULL, NULL);
    }
    return &instances; /* Waybar needs a pointer that is not NULL. */
}

void wbcffi_deinit(void *instance)
{
    (void)instance;
    if (--instances == 0) {
        g_signal_remove_emission_hook(enter_signal, enter_hook);
        g_signal_remove_emission_hook(press_signal, press_hook);
    }
}
