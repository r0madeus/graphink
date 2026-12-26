#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  FlMethodChannel* deep_link_channel;
  GPtrArray* pending_uris;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

static void queue_or_forward_uri(MyApplication* self, const gchar* uri) {
  if (uri == nullptr || !g_str_has_prefix(uri, "graphink://")) {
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
  gtk_window_set_title(window, "Graphink");

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  if (self->dart_entrypoint_arguments != nullptr) {
    fl_dart_project_set_dart_entrypoint_arguments(
        project, self->dart_entrypoint_arguments);
  }

  FlView* view = fl_view_new(project);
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
      messenger, "com.r0madeus.graphink/deep_link", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->deep_link_channel,
                                            deep_link_method_call_cb, self,
                                            nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::open (files and graphink:// URIs from command line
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
