#include "appmodel.h"

#include <QDir>
#include <QFile>
#include <QIcon>
#include <QPainter>
#include <QStandardPaths>
#include <QTextStream>

namespace {

// QtSvg is SVG Tiny: icons drawn with masks/filters (e.g. Snapshot, Decibels)
// come out as a solid block. Real glyphs leave most of the square transparent.
bool looksSolid(const QPixmap &pm)
{
    const QImage img = pm.toImage().convertToFormat(QImage::Format_ARGB32);
    qsizetype opaque = 0;
    for (int y = 0; y < img.height(); ++y)
        for (int x = 0; x < img.width(); ++x)
            opaque += qAlpha(img.pixel(x, y)) > 200;
    return opaque > img.width() * img.height() * 0.85;
}

// Minimal Desktop Entry parser: unlocalized keys of the [Desktop Entry] group.
QHash<QString, QString> readDesktopEntry(const QString &path)
{
    QHash<QString, QString> keys;
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
        return keys;
    QTextStream in(&f);
    bool inEntry = false;
    while (!in.atEnd()) {
        const QString line = in.readLine().trimmed();
        if (line.startsWith('[')) {
            inEntry = line == QLatin1String("[Desktop Entry]");
            continue;
        }
        const int eq = line.indexOf('=');
        if (!inEntry || line.startsWith('#') || eq <= 0)
            continue;
        const QString key = line.left(eq).trimmed();
        if (!key.contains('['))   // skip Name[de]= etc.
            keys.insert(key, line.mid(eq + 1).trimmed());
    }
    return keys;
}

// Split an Exec= line into argv and drop field codes (%f, %U, ...).
QStringList parseExec(const QString &exec)
{
    QStringList args;
    QString cur;
    bool quoted = false, hasToken = false;
    for (int i = 0; i < exec.size(); ++i) {
        const QChar c = exec[i];
        if (c == '"') { quoted = !quoted; hasToken = true; continue; }
        if (c == '\\' && quoted && i + 1 < exec.size()) { cur += exec[++i]; continue; }
        if (c.isSpace() && !quoted) {
            if (hasToken) args << cur;
            cur.clear(); hasToken = false;
            continue;
        }
        cur += c; hasToken = true;
    }
    if (hasToken) args << cur;

    QStringList out;
    for (QString a : std::as_const(args)) {
        if (a.size() == 2 && a[0] == '%' && a[1] != '%')
            continue;   // a lone field code
        a.replace(QLatin1String("%%"), QLatin1String("%"));
        out << a;
    }
    return out;
}

bool isTrue(const QString &v) { return v.compare(QLatin1String("true"), Qt::CaseInsensitive) == 0; }

} // namespace

AppModel::AppModel(QObject *parent) : QAbstractListModel(parent)
{
    // Directories in precedence order; the first file with a given id wins.
    QSet<QString> seen;
    const auto dirs = QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation);
    for (const QString &dir : dirs) {
        const auto files = QDir(dir).entryInfoList({"*.desktop"}, QDir::Files);
        for (const QFileInfo &fi : files) {
            const QString id = fi.completeBaseName();
            if (seen.contains(id))
                continue;
            seen.insert(id);   // even if hidden: a hidden user file masks the system one

            const auto k = readDesktopEntry(fi.filePath());
            if (k.value("Type") != QLatin1String("Application") || isTrue(k.value("NoDisplay"))
                || isTrue(k.value("Hidden")) || k.value("Exec").isEmpty())
                continue;
            // We are a phone shell built on GNOME's stack, so take both
            // markers: Phosh-only entries (phosh-mobile-settings is one) are
            // exactly the phone-shaped apps this shell wants, and dropping
            // them hid apps the owner could see were installed.
            const QString onlyIn = k.value("OnlyShowIn");
            if (!onlyIn.isEmpty()) {
                const auto desktops = onlyIn.split(';', Qt::SkipEmptyParts);
                if (!desktops.contains(QLatin1String("GNOME"))
                    && !desktops.contains(QLatin1String("Phosh")))
                    continue;
            }

            AppEntry e;
            e.id = id;
            e.name = k.value("Name", id);
            e.icon = k.value("Icon");
            e.exec = parseExec(k.value("Exec"));
            e.wmClass = k.value("StartupWMClass");
            // Phosh's and Plasma Mobile's markers for phone-adaptive apps
            e.mobile = k.value("X-Purism-FormFactor").contains(QLatin1String("Mobile"))
                    || k.value("X-KDE-FormFactor").contains(QLatin1String("handset"));
            if (!e.exec.isEmpty())
                m_apps << e;
        }
    }
    std::sort(m_apps.begin(), m_apps.end(), [](const AppEntry &a, const AppEntry &b) {
        return a.name.compare(b.name, Qt::CaseInsensitive) < 0;
    });
}

int AppModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_apps.size();
}

QVariant AppModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_apps.size())
        return {};
    const AppEntry &e = m_apps[index.row()];
    switch (role) {
    case IdRole: return e.id;
    case NameRole: return e.name;
    case IconRole: return e.icon;
    case ExecRole: return e.exec;
    case MobileRole: return e.mobile;
    case LetterRole: {
        const QChar c = e.name.isEmpty() ? QChar('#') : e.name[0].toLower();
        return c.isLetter() ? QString(c) : QStringLiteral("#");
    }
    }
    return {};
}

QHash<int, QByteArray> AppModel::roleNames() const
{
    return { { IdRole, "appId" }, { NameRole, "name" }, { IconRole, "icon" },
             { ExecRole, "exec" }, { LetterRole, "letter" }, { MobileRole, "mobile" } };
}

QStringList AppModel::letters() const
{
    QStringList out;
    for (const AppEntry &e : m_apps) {
        const QString letter = e.name.left(1).toUpper();
        if (!letter.isEmpty() && !out.contains(letter))
            out << letter;
    }
    out.sort();
    return out;
}

QVariantList AppModel::all() const
{
    QVariantList out;
    for (const AppEntry &e : m_apps)
        out << QVariantMap { { QStringLiteral("id"), e.id },
                             { QStringLiteral("name"), e.name },
                             { QStringLiteral("icon"), e.icon } };
    return out;
}

QVariantList AppModel::appsForLetter(const QString &letter) const
{
    QVariantList out;
    for (const AppEntry &e : m_apps) {
        if (e.name.left(1).toUpper() != letter.toUpper())
            continue;
        out << QVariantMap { { QStringLiteral("id"), e.id },
                             { QStringLiteral("name"), e.name },
                             { QStringLiteral("icon"), e.icon } };
    }
    return out;
}

QVariantList AppModel::appsFromLetter(const QString &letter, int limit) const
{
    QVariantList out;
    if (limit <= 0)
        return out;
    const QString from = letter.toUpper();

    // m_apps is already sorted by name, case-insensitively, so "the apps at
    // this letter and after it" is one walk from the first match.
    int start = -1;
    for (int i = 0; i < m_apps.size(); ++i) {
        if (m_apps[i].name.left(1).toUpper() >= from) {
            start = i;
            break;
        }
    }
    if (start < 0)
        return out;   // nothing at or after this letter

    // A short tail would leave the column half empty, so back up far enough to
    // fill it: the chosen letter still heads the list wherever possible, but
    // the last letters of the alphabet show what precedes them rather than a
    // gap.
    if (m_apps.size() - start < limit)
        start = qMax(0, m_apps.size() - limit);

    for (int i = start; i < m_apps.size() && out.size() < limit; ++i) {
        const AppEntry &e = m_apps[i];
        out << QVariantMap { { QStringLiteral("id"), e.id },
                             { QStringLiteral("name"), e.name },
                             { QStringLiteral("icon"), e.icon },
                             { QStringLiteral("letter"), e.name.left(1).toUpper() } };
    }
    return out;
}

QVariantMap AppModel::get(const QString &id) const
{
    for (const AppEntry &e : m_apps) {
        if (e.id.compare(id, Qt::CaseInsensitive) == 0
            || (!e.wmClass.isEmpty() && e.wmClass.compare(id, Qt::CaseInsensitive) == 0))
            return { { "appId", e.id }, { "name", e.name }, { "icon", e.icon },
                     { "exec", e.exec }, { "mobile", e.mobile } };
    }
    return {};
}

QPixmap IconProvider::requestPixmap(const QString &id, QSize *size, const QSize &requestedSize)
{
    const int px = requestedSize.width() > 0 ? requestedSize.width() : 96;
    QString name = id;
    bool white = name.endsWith(QLatin1String("/white"));
    if (white)
        name.chop(6);

    QIcon icon;
    if (white) {
        icon = QIcon::fromTheme(name + QLatin1String("-symbolic"));
        if (!icon.isNull() && looksSolid(icon.pixmap(QSize(px, px))))
            icon = QIcon();
        white = !icon.isNull();
    }
    if (icon.isNull())
        icon = name.startsWith('/') ? QIcon(name) : QIcon::fromTheme(name);
    if (icon.isNull())
        icon = QIcon::fromTheme(QStringLiteral("application-x-executable"));

    QPixmap pm = icon.pixmap(QSize(px, px));
    if (white && !pm.isNull()) {   // keep the shape, paint it white
        QPainter p(&pm);
        p.setCompositionMode(QPainter::CompositionMode_SourceIn);
        p.fillRect(pm.rect(), Qt::white);
    }
    if (size)
        *size = pm.size();
    return pm;
}
