#pragma once
// One private Wayland connection for the lifetime of an open overview.
#include <QScopeGuard>
#include <QDeadlineTimer>
#include <QCoreApplication>
#include <QImage>
#include <QPainter>
#include <cstring>
#include <map>
#include <poll.h>
#include <sys/mman.h>
#include <unistd.h>
#include "ext-foreign-toplevel-list.h"
#include "ext-image-capture-source.h"
#include "ext-image-copy-capture.h"

using Handle = ext_foreign_toplevel_handle_v1;
using Session = ext_image_copy_capture_session_v1;
using Frame = ext_image_copy_capture_frame_v1;

struct Capture {
    uint32_t w = 0, h = 0;
    bool argb = false, rgb = false, stopped = false, ready = false, finished = false;
    static Capture &get(void *p) { return *static_cast<Capture *>(p); }
};

static const ext_image_copy_capture_session_v1_listener constraints = {
    [](void *p, Session *, uint32_t w, uint32_t h) {
        Capture::get(p).w = w;
        Capture::get(p).h = h;
    },
    [](void *p, Session *, uint32_t fmt) {
        Capture::get(p).argb |= fmt == WL_SHM_FORMAT_ARGB8888;
        Capture::get(p).rgb |= fmt == WL_SHM_FORMAT_XRGB8888;
    },
    [](void *, Session *, wl_array *) {},
    [](void *, Session *, uint32_t, wl_array *) {},
    [](void *, Session *) {},
    [](void *p, Session *) { Capture::get(p).stopped = true; }
};

static const ext_image_copy_capture_frame_v1_listener events = {
    [](void *, Frame *, uint32_t) {},
    [](void *, Frame *, int32_t, int32_t, int32_t, int32_t) {},
    [](void *, Frame *, uint32_t, uint32_t, uint32_t) {},
    [](void *p, Frame *) { Capture::get(p).ready = Capture::get(p).finished = true; },
    [](void *p, Frame *, uint32_t) { Capture::get(p).finished = true; }
};

struct Client {
    ~Client() { if (display) wl_display_disconnect(display); }
    wl_display *display = nullptr;
    wl_shm *shm = nullptr;
    ext_foreign_toplevel_list_v1 *list = nullptr;
    ext_foreign_toplevel_image_capture_source_manager_v1 *sources = nullptr;
    ext_image_copy_capture_manager_v1 *manager = nullptr;
    std::map<Handle *, std::string> handles;
    static Client &get(void *p) { return *static_cast<Client *>(p); }

    bool connect() {
        display = wl_display_connect(nullptr);
        if (!display) return false;
        static const ext_foreign_toplevel_handle_v1_listener handleEvents = {
            [](void *p, Handle *h) {
                get(p).handles.erase(h);
                ext_foreign_toplevel_handle_v1_destroy(h);
            },
            [](void *, Handle *) {},
            [](void *, Handle *, const char *) {},
            [](void *, Handle *, const char *) {},
            [](void *p, Handle *h, const char *id) { get(p).handles[h] = id; }
        };
        static const ext_foreign_toplevel_list_v1_listener listEvents = {
            [](void *p, ext_foreign_toplevel_list_v1 *, Handle *h) {
                ext_foreign_toplevel_handle_v1_add_listener(h, &handleEvents, p);
            },
            [](void *, ext_foreign_toplevel_list_v1 *) {}
        };
        static const wl_registry_listener registryEvents = {
            [](void *p, wl_registry *r, uint32_t name, const char *type, uint32_t) {
                auto bind = [&](auto *&field, const wl_interface &iface) {
                    if (!strcmp(type, iface.name))
                        field = static_cast<std::remove_reference_t<decltype(field)>>(wl_registry_bind(r, name, &iface, 1));
                };
                auto &c = get(p);
                bind(c.shm, wl_shm_interface);
                bind(c.manager, ext_image_copy_capture_manager_v1_interface);
                bind(c.sources, ext_foreign_toplevel_image_capture_source_manager_v1_interface);
                if (!strcmp(type, ext_foreign_toplevel_list_v1_interface.name)) {
                    bind(c.list, ext_foreign_toplevel_list_v1_interface);
                    ext_foreign_toplevel_list_v1_add_listener(c.list, &listEvents, p);
                }
            },
            [](void *, wl_registry *, uint32_t) {}
        };
        auto *registry = wl_display_get_registry(display);
        wl_registry_add_listener(registry, &registryEvents, this);
        return wl_display_roundtrip(display) >= 0 && list && manager && sources && shm;
    }

    QImage copy(const std::string &id, int size) {
        if (wl_display_roundtrip(display) < 0) return {};
        Handle *handle = nullptr;
        for (auto &[h, key] : handles)
            if (id == key) handle = h;
        if (!handle) return {};

        Capture c;
        auto *source = ext_foreign_toplevel_image_capture_source_manager_v1_create_source(sources, handle);
        auto *session = ext_image_copy_capture_manager_v1_create_session(manager, source, 0);
        ext_image_capture_source_v1_destroy(source);
        ext_image_copy_capture_session_v1_add_listener(session, &constraints, &c);
        const auto cleanup = qScopeGuard([&] { ext_image_copy_capture_session_v1_destroy(session); });
        if (wl_display_roundtrip(display) < 0 || c.stopped || (!c.argb && !c.rgb) ||
            !c.w || !c.h || c.w > 16384 || c.h > 16384 || uint64_t(c.w)*c.h > 33554432) return {};
        const int w = c.w, h = c.h, bytes = w*h*4;
        int fd = memfd_create("kit-preview", MFD_CLOEXEC);
        if (fd < 0) return {};
        const auto closeFd = qScopeGuard([&] { close(fd); });
        if (ftruncate(fd, bytes)) return {};
        auto *data = mmap(nullptr, bytes, PROT_READ, MAP_SHARED, fd, 0);
        if (data == MAP_FAILED) return {};
        auto *pool = wl_shm_create_pool(shm, fd, bytes);
        const auto format = c.argb ? WL_SHM_FORMAT_ARGB8888 : WL_SHM_FORMAT_XRGB8888;
        auto *buffer = wl_shm_pool_create_buffer(pool, 0, w, h, w*4, format);
        wl_shm_pool_destroy(pool);
        auto *frame = ext_image_copy_capture_session_v1_create_frame(session);
        const auto release = qScopeGuard([&] {
            ext_image_copy_capture_frame_v1_destroy(frame);
            wl_buffer_destroy(buffer);
            munmap(data, bytes);
        });
        ext_image_copy_capture_frame_v1_add_listener(frame, &events, &c);
        ext_image_copy_capture_frame_v1_attach_buffer(frame, buffer);
        ext_image_copy_capture_frame_v1_damage_buffer(frame, 0, 0, w, h);
        ext_image_copy_capture_frame_v1_capture(frame);
        wl_display_flush(display);
        pollfd socket{wl_display_get_fd(display), POLLIN, 0};
        QDeadlineTimer timeout(250);
        while (!c.finished && !c.stopped && !timeout.hasExpired()) {
            if (poll(&socket, 1, int(timeout.remainingTime())) <= 0 || wl_display_dispatch(display) < 0) break;
        }
        if (!c.ready) return {};
        // Window captures contain premultiplied pixels. Composite against
        // the preview's own backing before filtering or uploading to Qt.
        QImage pixels(static_cast<const uchar *>(data), w, h, w*4,
                      format == WL_SHM_FORMAT_ARGB8888 ? QImage::Format_ARGB32_Premultiplied
                                                       : QImage::Format_RGB32);
        QImage image(w, h, QImage::Format_RGB32);
        if (image.isNull()) return {};
        if (format == WL_SHM_FORMAT_ARGB8888) {
            image.fill(qRgb(24, 25, 30));
            QPainter painter(&image);
            painter.drawImage(0, 0, pixels);
        } else {
            // XRGB leaves the high byte unspecified. Qt RGB32 requires 0xff.
            const auto *src = reinterpret_cast<const QRgb *>(pixels.constBits());
            auto *dst = reinterpret_cast<QRgb *>(image.bits());
            for (int i = 0; i < w*h; ++i) dst[i] = src[i] | 0xff000000u;
        }
        if (std::max(w,h) > size)
            return image.scaled(size, size, Qt::KeepAspectRatio, Qt::SmoothTransformation);
        return image;
    }
};
