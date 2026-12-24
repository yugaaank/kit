#include "client.h"
#include <QQmlExtensionPlugin>
#include <QQmlEngine>
#include <QQuickImageProvider>
#include <QtConcurrentRun>
#include <QFutureWatcher>
#include <QMutex>
#include <QPointer>
#include <QUuid>

// URLs carry only a local token. QImage's implicit sharing keeps the pixels
// out of the JavaScript heap, including when both views use the same frame.
struct Frames {
    QMutex mutex;
    QHash<QString, QImage> images;
};

class Provider : public QQuickImageProvider {
public:
    std::shared_ptr<Frames> frames = std::make_shared<Frames>();
    Provider() : QQuickImageProvider(Image) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &) override {
        QMutexLocker lock(&frames->mutex);
        auto image = frames->images.value(id);
        if (size) *size = image.size();
        return image;
    }
};

class PreviewStream : public QObject {
    Q_OBJECT
    std::shared_ptr<Client> client;
    QHash<QString, QString> tokens;
    std::shared_ptr<Frames> frames;
    bool busy = false;
public:
    ~PreviewStream() override {
        if (!frames) return;
        QMutexLocker lock(&frames->mutex);
        for (const auto &key : std::as_const(tokens)) frames->images.remove(key);
    }

    Q_INVOKABLE void stop() {
        client.reset();
        busy = false;
    }
    Q_INVOKABLE void prune(const QStringList &ids) {
        if (!frames) return;
        QMutexLocker lock(&frames->mutex);
        for (auto it = tokens.begin(); it != tokens.end();) {
            if (ids.contains(it.key())) { ++it; continue; }
            frames->images.remove(it.value());
            it = tokens.erase(it);
        }
    }
    Q_INVOKABLE void request(const QString &id, int extent) {
        if (busy || id.isEmpty()) return;
        if (!frames) {
            auto *provider = static_cast<Provider *>(qmlEngine(this)->imageProvider("espreview"));
            frames = provider->frames;
        }
        if (!client) client = std::make_shared<Client>();
        auto connection = client;
        busy = true;
        auto watcher = new QFutureWatcher<QImage>(this);
        connect(watcher, &QFutureWatcher<QImage>::finished, this, [this, watcher, connection, id] {
            watcher->deleteLater();
            if (client != connection) return;
            busy = false;
            const auto image = watcher->result();
            QString url;
            if (!image.isNull()) {
                QMutexLocker lock(&frames->mutex);
                const QString old = tokens.value(id);
                if (frames->images.value(old).cacheKey() != image.cacheKey()) {
                    frames->images.remove(old);
                    const auto key = QUuid::createUuid().toString(QUuid::WithoutBraces);
                    frames->images.insert(key, image);
                    tokens[id] = key;
                    url = "image://espreview/" + key;
                }
            }
            emit ready(id, url);
        });
        QImage previous;
        {
            QMutexLocker lock(&frames->mutex);
            previous = frames->images.value(tokens.value(id));
        }
        watcher->setFuture(QtConcurrent::run([connection, id, extent, previous] {
            if (!connection->display && !connection->connect()) return QImage();
            if (!connection->list || !connection->manager || !connection->sources || !connection->shm) return QImage();
            auto image = connection->copy(id.toStdString(), std::clamp(extent, 128, 4096));
            return image == previous ? previous : image;
        }));
    }
signals:
    void ready(QString id, QString url);
};

class FramesPlugin : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override {
        qmlRegisterType<PreviewStream>(uri, 1, 0, "PreviewStream");
    }
    void initializeEngine(QQmlEngine *engine, const char *) override {
        engine->addImageProvider("espreview", new Provider);
    }
};
#include "plugin.moc"
