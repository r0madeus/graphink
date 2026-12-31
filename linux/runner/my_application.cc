#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  FlMethodChannel* deep_link_channel;
  GPtrArray* pending_uris;
  FlMethodChannel* chrome_channel;
  GtkWidget* header_bar;
  FlView* view;
  GtkCssProvider* css_provider;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

static void queue_or_forward_uri(MyApplication* self, const gchar* uri) {
  if (uri == nullptr || (!g_str_has_prefix(uri, "locus://") &&
                         !g_str_has_prefix(uri, "graphink://"))) {
    return;
  }
  if (self->deep_link_channel != nullptr) {
    g_autoptr(FlValue) args = fl_value_new_string(uri);
    fl_method_channel_invoke_method(self->deep_link_channel, "onUri", args,
                                    nullptr, nullptr, nullptr);
    return;
  }
  if (self->pending_uris == nullptr) {
    self->pending_uris =
        g_ptr_array_new_with_free_func(reinterpret_cast<GDestroyNotify>(g_free));
  }
  g_ptr_array_add(self->pending_uris, g_strdup(uri));
}

static void deep_link_method_call_cb(FlMethodChannel* channel,
                                     FlMethodCall* method_call,
                                     gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  const gchar* name = fl_method_call_get_name(method_call);
  if (g_strcmp0(name, "getPendingUris") == 0) {
    g_autoptr(FlValue) list = fl_value_new_list();
    if (self->pending_uris != nullptr) {
      for (guint i = 0; i < self->pending_uris->len; i++) {
        const gchar* uri =
            static_cast<const gchar*>(g_ptr_array_index(self->pending_uris, i));
        fl_value_append_take(list, fl_value_new_string(uri));
      }
      g_ptr_array_set_size(self->pending_uris, 0);
    }
    fl_method_call_respond_success(method_call, list, nullptr);
  } else {
    fl_method_call_respond_not_implemented(method_call, nullptr);
  }
}

static GtkWindow* chrome_window(MyApplication* self) {
  if (self->view == nullptr) return nullptr;
  return GTK_WINDOW(gtk_widget_get_toplevel(GTK_WIDGET(self->view)));
}

static gboolean pointer_root_position(gint* root_x, gint* root_y) {
  GdkDisplay* display = gdk_display_get_default();
  if (display == nullptr) return FALSE;
  GdkSeat* seat = gdk_display_get_default_seat(display);
  if (seat == nullptr) return FALSE;
  GdkDevice* pointer = gdk_seat_get_pointer(seat);
  if (pointer == nullptr) return FALSE;
  gdk_device_get_position(pointer, nullptr, root_x, root_y);
  return TRUE;
}

static GdkWindowEdge resize_edge_for_name(const gchar* name) {
  if (g_strcmp0(name, "left") == 0) return GDK_WINDOW_EDGE_WEST;
  if (g_strcmp0(name, "right") == 0) return GDK_WINDOW_EDGE_EAST;
  if (g_strcmp0(name, "top") == 0) return GDK_WINDOW_EDGE_NORTH;
  if (g_strcmp0(name, "bottom") == 0) return GDK_WINDOW_EDGE_SOUTH;
  if (g_strcmp0(name, "topLeft") == 0) return GDK_WINDOW_EDGE_NORTH_WEST;
  if (g_strcmp0(name, "topRight") == 0) return GDK_WINDOW_EDGE_NORTH_EAST;
  if (g_strcmp0(name, "bottomLeft") == 0) return GDK_WINDOW_EDGE_SOUTH_WEST;
  if (g_strcmp0(name, "bottomRight") == 0) return GDK_WINDOW_EDGE_SOUTH_EAST;
  return GDK_WINDOW_EDGE_NORTH_WEST;
}

// Applies theme colors and handles the custom frameless desktop title bar.
static void chrome_method_call_cb(FlMethodChannel* channel,
                                  FlMethodCall* method_call,
                                  gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  const gchar* method = fl_method_call_get_name(method_call);

  if (g_strcmp0(method, "setChrome") == 0) {
    FlValue* args = fl_method_call_get_args(method_call);
    if (fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
      fl_method_call_respond_success(method_call, nullptr, nullptr);
      return;
    }
    FlValue* dark_v = fl_value_lookup_string(args, "dark");
    FlValue* surface_v = fl_value_lookup_string(args, "surface");
    if (dark_v == nullptr || surface_v == nullptr) {
      fl_method_call_respond_success(method_call, nullptr, nullptr);
      return;
    }
    gboolean dark = fl_value_get_bool(dark_v);
    gint64 surface = fl_value_get_int(surface_v);

    GtkSettings* settings = gtk_settings_get_default();
    if (settings != nullptr) {
      g_object_set(settings, "gtk-application-prefer-dark-theme", dark, nullptr);
    }

    if (self->view != nullptr) {
      GdkRGBA bg;
      bg.red = ((surface >> 16) & 0xFF) / 255.0;
      bg.green = ((surface >> 8) & 0xFF) / 255.0;
      bg.blue = (surface & 0xFF) / 255.0;
      bg.alpha = 1.0;
      fl_view_set_background_color(self->view, &bg);
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  GtkWindow* window = chrome_window(self);
  if (window == nullptr) {
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  if (g_strcmp0(method, "startDrag") == 0) {
    gint root_x = 0;
    gint root_y = 0;
    if (pointer_root_position(&root_x, &root_y)) {
      gtk_window_begin_move_drag(window, 1, root_x, root_y,
                                 gtk_get_current_event_time());
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }
  if (g_strcmp0(method, "startResize") == 0) {
    const gchar* edge_name = nullptr;
    FlValue* args = fl_method_call_get_args(method_call);
    if (fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue* edge_v = fl_value_lookup_string(args, "edge");
      if (edge_v != nullptr && fl_value_get_type(edge_v) == FL_VALUE_TYPE_STRING) {
        edge_name = fl_value_get_string(edge_v);
      }
    }
    gint root_x = 0;
    gint root_y = 0;
    if (pointer_root_position(&root_x, &root_y)) {
      gtk_window_begin_resize_drag(window, resize_edge_for_name(edge_name), 1,
                                   root_x, root_y,
                                   gtk_get_current_event_time());
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }
  if (g_strcmp0(method, "minimize") == 0) {
    gtk_window_iconify(window);
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }
  if (g_strcmp0(method, "toggleMaximize") == 0) {
    if (gtk_window_is_maximized(window)) {
      gtk_window_unmaximize(window);
    } else {
      gtk_window_maximize(window);
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }
  if (g_strcmp0(method, "isMaximized") == 0) {
    g_autoptr(FlValue) result =
        fl_value_new_bool(gtk_window_is_maximized(window));
    fl_method_call_respond_success(method_call, result, nullptr);
    return;
  }
  if (g_strcmp0(method, "close") == 0) {
    gtk_window_close(window);
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  fl_method_call_respond_not_implemented(method_call, nullptr);
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  // Single-instance behavior: focus existing window instead of spawning another.
  GtkWindow* existing =
      gtk_application_get_active_window(GTK_APPLICATION(application));
  if (existing != nullptr) {
    gtk_window_present(existing);
    return;
  }

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  gtk_window_set_default_size(window, 1280, 720);
  gtk_window_set_title(window, "Locus");

  // Frameless window: Flutter draws the unified Obsidian-style top bar and
  // window controls through the window_chrome channel.
  gtk_window_set_decorated(window, FALSE);

  // Start dark to avoid a light flash before the first theme sync.
  GtkSettings* settings = gtk_settings_get_default();
  if (settings != nullptr) {
    g_object_set(settings, "gtk-application-prefer-dark-theme", TRUE, nullptr);
  }

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  // Flutter 3.50 Impeller OpenGLES keeps dramatically more idle VRAM than
  // Skia on Linux (especially AMD/Mesa Wayland; flutter/flutter #194433,
  // #191497, #190613). Default to Skia; set LOCUS_RENDERER=impeller to opt in.
  const gchar* locus_renderer = g_getenv("LOCUS_RENDERER");
  const gboolean use_impeller =
      locus_renderer != nullptr &&
      g_ascii_strcasecmp(locus_renderer, "impeller") == 0;
  fl_dart_project_set_enable_impeller(project, use_impeller);
  if (self->dart_entrypoint_arguments != nullptr) {
    fl_dart_project_set_dart_entrypoint_arguments(
        project, self->dart_entrypoint_arguments);
  }

  FlView* view = fl_view_new(project);
  self->view = view;
  GdkRGBA background_color;
  gdk_rgba_parse(&background_color, "#09090B");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  FlBinaryMessenger* messenger =
      fl_engine_get_binary_messenger(fl_view_get_engine(view));
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->deep_link_channel = fl_method_channel_new(
      messenger, "com.r0madeus.locus/deep_link", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->deep_link_channel,
                                            deep_link_method_call_cb, self,
                                            nullptr);

  self->chrome_channel = fl_method_channel_new(
      messenger, "com.r0madeus.locus/window_chrome", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->chrome_channel,
                                            chrome_method_call_cb, self,
                                            nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::open (files and locus:// URIs from command line
// or from a second instance forwarded through GApplication's single-instance
// mechanism).
static void my_application_open(GApplication* application, GFile** files,
                                gint n_files, const gchar* hint) {
  MyApplication* self = MY_APPLICATION(application);
  for (gint i = 0; i < n_files; i++) {
    g_autofree gchar* uri = g_file_get_uri(files[i]);
    queue_or_forward_uri(self, uri);
  }
  GtkWindow* existing =
      gtk_application_get_active_window(GTK_APPLICATION(application));
  if (existing != nullptr) {
    gtk_window_present(existing);
  } else {
    my_application_activate(application);
  }
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_pointer(&self->pending_uris, g_ptr_array_unref);
  self->deep_link_channel = nullptr;
  self->chrome_channel = nullptr;
  self->header_bar = nullptr;
  self->view = nullptr;
  g_clear_object(&self->css_provider);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->open = my_application_open;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {
  self->deep_link_channel = nullptr;
  self->pending_uris = nullptr;
  self->chrome_channel = nullptr;
  self->header_bar = nullptr;
  self->view = nullptr;
  self->css_provider = nullptr;
}

MyApplication* my_application_new() {
  g_set_prgname(APPLICATION_ID);

#if GLIB_CHECK_VERSION(2, 74, 0)
  constexpr GApplicationFlags kAppFlags =
      static_cast<GApplicationFlags>(G_APPLICATION_DEFAULT_FLAGS |
                                     G_APPLICATION_HANDLES_OPEN);
#else
  constexpr GApplicationFlags kAppFlags =
      static_cast<GApplicationFlags>(G_APPLICATION_FLAGS_NONE |
                                     G_APPLICATION_HANDLES_OPEN);
#endif

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID,
                                     "flags", kAppFlags,
                                     nullptr));
}
