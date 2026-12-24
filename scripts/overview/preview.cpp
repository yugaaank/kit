// Standalone fallback for installations without the Qt Quick extension.
#include "client.h"
#include <QBuffer>
#include <QCache>
#include <iostream>

struct Encoder {
    QCache<QByteArray, QImage> previous{32 * 1024 * 1024};
    QByteArray encode(const std::string &id, const QImage &image, bool force) {
        if (image.isNull()) return {};
        const auto key = QByteArray::fromStdString(id);
        const auto *last = previous.object(key);
        if (!force && last && image == *last) return "=";
        QBuffer jpeg;
        jpeg.open(QIODevice::WriteOnly);
        if (!image.save(&jpeg, "JPEG", 94)) return {};
        const int cost = image.sizeInBytes();
        if (cost <= previous.maxCost())
            previous.insert(key, new QImage(image), cost);
        return jpeg.data().toBase64();
    }
};

int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    Client client;
    if (!client.connect()) return 1;
    Encoder encoder;
    std::string id;
    int size;
    while (std::cin >> id >> size) {
        const auto image = client.copy(id, int(std::clamp(std::abs(qint64(size)), 128LL, 4096LL)));
        const auto data = encoder.encode(id, image, size < 0);
        std::cout << (data.isEmpty() ? "-" : data.constData()) << std::endl;
        if (wl_display_get_error(client.display)) break;
    }

}
