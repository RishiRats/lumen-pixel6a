// Installed apps, read from freedesktop .desktop files (the same source GNOME,
// Phosh and Plasma use), plus an icon provider for QML.
#pragma once

#include <QAbstractListModel>
#include <QQuickImageProvider>

struct AppEntry
{
    QString id;         // desktop file id without ".desktop", e.g. org.gnome.Calculator
    QString name;
    QString icon;       // icon theme name or absolute path
    QStringList exec;   // argv with field codes removed
    QString wmClass;    // StartupWMClass, for apps whose window app_id differs from id
    bool mobile = false;
};

class AppModel : public QAbstractListModel
{
    Q_OBJECT
public:
    enum Role { IdRole = Qt::UserRole + 1, NameRole, IconRole, ExecRole, LetterRole, MobileRole };

    explicit AppModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    // App by desktop id or window app_id; empty map if unknown.
    Q_INVOKABLE QVariantMap get(const QString &id) const;
    // For the A-Z rail: which letters have apps, and what is under one.
    Q_INVOKABLE QStringList letters() const;
    Q_INVOKABLE QVariantList all() const;
    Q_INVOKABLE QVariantList appsForLetter(const QString &letter) const;
    // The rail's list: start at `letter` and keep going down the alphabet
    // until `limit` rows are filled, so a letter with two apps still shows a
    // full column instead of two rows and a hole (Niagara does this, and the
    // owner asked for it). Each entry carries its own letter so the view can
    // mark where one section ends and the next begins.
    Q_INVOKABLE QVariantList appsFromLetter(const QString &letter, int limit) const;

private:
    QList<AppEntry> m_apps;
};

// image://icon/<name>          full-colour themed icon
// image://icon/<name>/white    "-symbolic" variant painted white (tile style),
//                              falling back to the full-colour icon
class IconProvider : public QQuickImageProvider
{
public:
    IconProvider() : QQuickImageProvider(QQuickImageProvider::Pixmap) {}
    QPixmap requestPixmap(const QString &id, QSize *size, const QSize &requestedSize) override;
};
