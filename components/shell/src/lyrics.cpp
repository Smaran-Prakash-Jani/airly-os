// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include "lyrics.h"

#include <KConfigGroup>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrlQuery>

#include <algorithm>
#include <cmath>

using namespace Qt::StringLiterals;

namespace
{
const auto Server = u"https://lrclib.net/api/"_s;
// LRCLIB asks apps to say who they are.
const QByteArray Agent = "Airly OS (https://github.com/Smaran-Prakash-Jani/airly-os)";
// A song with no lyrics there is looked up again after a week: they may have been added.
constexpr qint64 RetryNoneSecs = 7 * 24 * 3600;
// Lines show a moment early, as they do on a phone: the eye is slower than the ear.
constexpr qint64 LeadMs = 250;
}

Lyrics::Lyrics(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"kdeglobals"_s))
    , m_watcher(KConfigWatcher::create(m_config))
{
    m_ticker.setInterval(120);
    connect(&m_ticker, &QTimer::timeout, this, &Lyrics::tick);
    m_settle.setSingleShot(true);
    m_settle.setInterval(400);
    connect(&m_settle, &QTimer::timeout, this, &Lyrics::lookUp);
    connect(m_watcher.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &group) {
        if (group.name() == u"Airly"_s) {
            readSetting();
        }
    });
    readSetting();
}

void Lyrics::readSetting()
{
    const bool enabled = m_config->group(u"Airly"_s).readEntry("SongLyrics", true);
    if (enabled == m_enabled) {
        return;
    }
    m_enabled = enabled;
    Q_EMIT enabledChanged();
    m_song.clear();
    songEdited();
}

void Lyrics::setTitle(const QString &title)
{
    if (title != m_title) {
        m_title = title;
        songEdited();
    }
}

void Lyrics::setArtist(const QString &artist)
{
    if (artist != m_artist) {
        m_artist = artist;
        songEdited();
    }
}

void Lyrics::setAlbum(const QString &album)
{
    if (album != m_album) {
        m_album = album;
        songEdited();
    }
}

void Lyrics::setLength(qlonglong length)
{
    if (length != m_length) {
        m_length = length;
        songEdited();
    }
}

void Lyrics::setPosition(qlonglong position)
{
    m_position = position;
    m_since.start();
    Q_EMIT positionChanged();
    tick();
}

void Lyrics::setPlaying(bool playing)
{
    if (playing == m_playing) {
        return;
    }
    // Keep the position reached so far as the new starting point.
    m_position = nowMs() * 1000;
    m_since.start();
    m_playing = playing;
    Q_EMIT playingChanged();
    if (m_playing && available()) {
        m_ticker.start();
    } else {
        m_ticker.stop();
    }
    tick();
}

void Lyrics::songEdited()
{
    Q_EMIT songChanged();
    m_settle.start();
}

qint64 Lyrics::nowMs() const
{
    qint64 ms = m_position / 1000;
    if (m_playing && m_since.isValid()) {
        ms += m_since.elapsed();
    }
    return ms;
}

QString Lyrics::cachePath() const
{
    const QByteArray key = QStringList{m_artist, m_title, m_album, QString::number(std::llround(m_length / 1e6))}.join(u'\n').toUtf8();
    return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + u"/airly/lyrics/"_s
        + QString::fromLatin1(QCryptographicHash::hash(key, QCryptographicHash::Sha1).toHex()) + u".lrc"_s;
}

void Lyrics::lookUp()
{
    const QString song = QStringList{m_artist, m_title, m_album, QString::number(m_length / 1000000)}.join(u'\n');
    if (song == m_song) {
        return;
    }
    m_song = song;
    if (m_reply) {
        m_reply->abort();
    }
    setLines({});
    if (!m_enabled || m_title.trimmed().isEmpty() || m_artist.trimmed().isEmpty()) {
        return;
    }

    const QString cacheFile = cachePath();
    QFile cached(cacheFile);
    if (cached.open(QIODevice::ReadOnly)) {
        const QByteArray lrc = cached.readAll();
        const bool stale = lrc.isEmpty() && QFileInfo(cacheFile).lastModified().secsTo(QDateTime::currentDateTime()) > RetryNoneSecs;
        if (!stale) {
            setLines(parse(QString::fromUtf8(lrc)));
            return;
        }
    }

    if (!m_network) {
        m_network = new QNetworkAccessManager(this);
    }
    QUrl url(Server + u"get"_s);
    QUrlQuery query;
    query.addQueryItem(u"track_name"_s, m_title);
    query.addQueryItem(u"artist_name"_s, m_artist);
    if (!m_album.isEmpty()) {
        query.addQueryItem(u"album_name"_s, m_album);
    }
    if (m_length > 0) {
        query.addQueryItem(u"duration"_s, QString::number(std::llround(m_length / 1e6)));
    }
    url.setQuery(query);
    QNetworkRequest request(url);
    request.setHeader(QNetworkRequest::UserAgentHeader, Agent);
    request.setTransferTimeout(15000);
    QNetworkReply *reply = m_network->get(request);
    m_reply = reply;
    connect(reply, &QNetworkReply::finished, this, [this, reply, cacheFile, song] {
        reply->deleteLater();
        if (song != m_song) {
            return; // another song since
        }
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (status == 404) {
            searchFallback(cacheFile);
            return;
        }
        if (reply->error() != QNetworkReply::NoError) {
            m_song.clear(); // offline or the server is busy: try again with the next song change
            return;
        }
        const QJsonObject answer = QJsonDocument::fromJson(reply->readAll()).object();
        finish(cacheFile, answer.value(u"instrumental"_s).toBool() ? QString() : answer.value(u"syncedLyrics"_s).toString());
    });
}

// No exact match for the album and length: the closest recording with timed lyrics, if its
// length is within two and a half seconds of the song's (another cut would be out of time).
void Lyrics::searchFallback(const QString &cacheFile)
{
    QUrl url(Server + u"search"_s);
    QUrlQuery query;
    query.addQueryItem(u"track_name"_s, m_title);
    query.addQueryItem(u"artist_name"_s, m_artist);
    url.setQuery(query);
    QNetworkRequest request(url);
    request.setHeader(QNetworkRequest::UserAgentHeader, Agent);
    request.setTransferTimeout(15000);
    QNetworkReply *reply = m_network->get(request);
    m_reply = reply;
    const QString song = m_song;
    const double seconds = m_length / 1e6;
    connect(reply, &QNetworkReply::finished, this, [this, reply, cacheFile, song, seconds] {
        reply->deleteLater();
        if (song != m_song) {
            return;
        }
        if (reply->error() != QNetworkReply::NoError) {
            m_song.clear();
            return;
        }
        QString best;
        double bestGap = 2.5;
        const QJsonArray results = QJsonDocument::fromJson(reply->readAll()).array();
        for (const QJsonValue &value : results) {
            const QJsonObject entry = value.toObject();
            const QString lrc = entry.value(u"syncedLyrics"_s).toString();
            const double gap = seconds > 0 ? std::abs(entry.value(u"duration"_s).toDouble() - seconds) : 0;
            if (!lrc.isEmpty() && !entry.value(u"instrumental"_s).toBool() && gap <= bestGap) {
                best = lrc;
                bestGap = gap;
            }
        }
        finish(cacheFile, best);
    });
}

void Lyrics::finish(const QString &cacheFile, const QString &lrc)
{
    QDir().mkpath(QFileInfo(cacheFile).path());
    QSaveFile file(cacheFile);
    if (file.open(QIODevice::WriteOnly)) {
        file.write(lrc.toUtf8());
        file.commit();
    }
    setLines(parse(lrc));
}

QList<Lyrics::Line> Lyrics::parse(const QString &lrc)
{
    // "[01:02.34] words", a line may carry several times; [ar:...] and other tags are skipped.
    static const QRegularExpression stamp(u"\\[(\\d+):(\\d+(?:[.:]\\d+)?)\\]"_s);
    QList<Line> lines;
    const QStringList rows = lrc.split(u'\n');
    for (const QString &row : rows) {
        QList<qint64> times;
        qsizetype end = 0;
        auto match = stamp.match(row);
        while (match.hasMatch() && match.capturedStart() == end) {
            const double seconds = match.captured(2).replace(u':', u'.').toDouble();
            times.append(match.captured(1).toLongLong() * 60000 + std::llround(seconds * 1000));
            end = match.capturedEnd();
            match = stamp.match(row, end);
        }
        const QString text = row.mid(end).trimmed();
        for (const qint64 ms : std::as_const(times)) {
            lines.append({ms, text});
        }
    }
    std::stable_sort(lines.begin(), lines.end(), [](const Line &a, const Line &b) {
        return a.ms < b.ms;
    });
    // Lyrics where every line is empty (an instrumental marked with times) count as none.
    if (std::all_of(lines.cbegin(), lines.cend(), [](const Line &line) {
            return line.text.isEmpty();
        })) {
        lines.clear();
    }
    return lines;
}

void Lyrics::setLines(const QList<Line> &lines)
{
    const bool had = available();
    m_lines = lines;
    m_current = -2; // tick() announces the line
    if (had || available()) {
        Q_EMIT linesChanged();
    }
    if (m_playing && available()) {
        m_ticker.start();
    } else {
        m_ticker.stop();
    }
    tick();
}

void Lyrics::tick()
{
    int index = -1;
    if (!m_lines.isEmpty()) {
        const qint64 now = nowMs() + LeadMs;
        const auto after = std::upper_bound(m_lines.cbegin(), m_lines.cend(), now, [](qint64 ms, const Line &line) {
            return ms < line.ms;
        });
        index = int(after - m_lines.cbegin()) - 1;
    }
    if (index != m_current) {
        m_current = index;
        Q_EMIT currentChanged();
    }
}

QString Lyrics::textAt(const QList<Line> &lines, int index)
{
    return index >= 0 && index < lines.size() ? lines.at(index).text : QString();
}

QString Lyrics::line() const
{
    return textAt(m_lines, m_current);
}

QString Lyrics::previousLine() const
{
    return textAt(m_lines, m_current - 1);
}

QString Lyrics::nextLine() const
{
    return textAt(m_lines, m_current + 1);
}
