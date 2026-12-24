#include <QGuiApplication>
#include <QtQml/qqml.h>
#include <QQmlExtensionPlugin>

// A quick tap can release Alt before the switcher receives keyboard focus.
// Ask Qt for the Wayland seat's current modifier state after the panel maps.
class SwitchKeysProbe : public QObject {
    Q_OBJECT
public:
    Q_INVOKABLE bool altHeld() const {
        return QGuiApplication::queryKeyboardModifiers().testFlag(Qt::AltModifier);
    }
};

class SwitchKeysPlugin : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override {
        qmlRegisterType<SwitchKeysProbe>(uri, 1, 0, "SwitchKeysProbe");
    }
};
#include "switchkeys.moc"
