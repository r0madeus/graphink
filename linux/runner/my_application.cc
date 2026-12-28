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

// Applies theme colors to the GTK header bar and Flutter background.
static void chrome_method_call_cb(FlMethodChannel* channel,
                                  FlMethodCall* method_call,
                                  gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (g_strcmp0(fl_method_call_get_name(method_call), "setChrome") != 0) {
    fl_method_call_respond_not_implemented(method_call, nullptr);
    return;
  }
  FlValue* args = fl_method_call_get_args(method_call);
  if (fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }
  FlValue* dark_v = fl_value_lookup_string(args, "dark");
  FlValue* surface_v = fl_value_lookup_string(args, "surface");
  FlValue* ink_v = fl_value_lookup_string(args, "ink");
  FlValue* border_v = fl_value_lookup_string(args, "border");
  if (dark_v == nullptr || surface_v == nullptr || ink_v == nullptr ||
      border_v == nullptr) {
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }
  gboolean dark = fl_value_get_bool(dark_v);
  gint64 surface = fl_value_get_int(surface_v);
  gint64 ink = fl_value_get_int(ink_v);
  gint64 border = fl_value_get_int(border_v);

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

  if (self->css_provider != nullptr) {
    g_autofree gchar* css = g_strdup_printf(
        "headerbar.locus-chrome, headerbar.locus-chrome:backdrop {"
        " background: #%06x; color: #%06x; border-bottom: 1px solid #%06x;"
        " box-shadow: none; }"
        "headerbar.locus-chrome label, headerbar.locus-chrome button {"
        " color: #%06x; }",
        (guint)surface, (guint)ink, (guint)border, (guint)ink);
    gtk_css_provider_load_from_data(self->css_provider, css, -1, nullptr);
  }
  fl_method_call_respond_success(method_call, nullptr, nullptr);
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

  // Client-side header bar: native GNOME look that follows the app theme.
  GtkWidget* header_bar = gtk_header_bar_new();
  gtk_header_bar_set_show_close_button(GTK_HEADER_BAR(header_bar), TRUE);
  gtk_header_bar_set_title(GTK_HEADER_BAR(header_bar), "Locus");
  gtk_style_context_add_class(gtk_widget_get_style_context(header_bar),
                              "locus-chrome");
  gtk_widget_show(header_bar);
  gtk_window_set_titlebar(window, header_bar);
  self->header_bar = header_bar;

  // Start dark to avoid a light flash before the first theme sync.
  GtkSettings* settings = gtk_settings_get_default();
  if (settings != nullptr) {
    g_object_set(settings, "gtk-application-prefer-dark-theme", TRUE, nullptr);
  }
  self->css_provider = gtk_css_provider_new();
  gtk_css_provider_load_from_data(
      self->css_provider,
      "headerbar.locus-chrome { background: #09090B; color: #FAFAFA;"
      " box-shadow: none; }",
      -1, nullptr);
  GdkScreen* screen = gdk_screen_get_default();
  if (screen != nullptr) {
    gtk_style_context_add_provider_for_screen(
        screen, GTK_STYLE_PROVIDER(self->css_provider),
        GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
  }

  g_autoptr(FlDartProject) project = fl_dart_project_new();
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
