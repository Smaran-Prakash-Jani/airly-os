// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#pragma once

#include <KConfigWatcher>
#include <KSharedConfig>
#include <QElapsedTimer>
#include <QList>
#include <QObject>
#include <QPointer>
#include <QTimer>
#include <QtQmlIntegration/qqmlintegration.h>

class QNetworkAccessManager;
class QNetworkReply;

/// The lyrics of the song playing, line by line in time with it (the notch, the screen saver).
/// Give it the song (title, artist, album, length) and the player's position as MPRIS reports
/// them; it moves the position on by itself between reports while the song plays.
///
/// Lyrics with timings come from LRCLIB (lrclib.net, a free, open database), which is sent the
/// song's title, artist, album and length, nothing else; answers are kept in
/// ~/.cache/airly/lyrics, so a song is looked up once. Off when kdeglobals [Airly] SongLyrics is
/// false (System Settings > Appearance).
class Lyrics : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString title READ title WRITE setTitle NOTIFY songChanged)
    Q_PROPERTY(QString artist READ artist WRITE setArtist NOTIFY songChanged)
    Q_PROPERTY(QString album READ album WRITE setAlbum NOTIFY songChanged)
    /// Microseconds, like MPRIS.
    Q_PROPERTY(qlonglong length READ length WRITE setLength NOTIFY songChanged)
    /// Microseconds: the position the player last reported.
    Q_PROPERTY(qlonglong position READ position WRITE setPosition NOTIFY positionChanged)
    Q_PROPERTY(bool playing READ playing WRITE setPlaying NOTIFY playingChanged)
    /// Lyrics may be looked up (the setting).
    Q_PROPERTY(bool enabled READ enabled NOTIFY enabledChanged)
    /// This song's lyrics, with timings, are here.
    Q_PROPERTY(bool available READ available NOTIFY linesChanged)
    /// The line being sung, the one before it and the one after ("" if none).
    Q_PROPERTY(QString line READ line NOTIFY currentChanged)
    Q_PROPERTY(QString previousLine READ previousLine NOTIFY currentChanged)
    Q_PROPERTY(QString nextLine READ nextLine NOTIFY currentChanged)
    /// Index of the line being sung; -1 before the first.
    Q_PROPERTY(int current READ current NOTIFY currentChanged)

public:
    explicit Lyrics(QObject *parent = nullptr);

    QString title() const { return m_title; }
    void setTitle(const QString &title);
    QString artist() const { return m_artist; }
    void setArtist(const QString &artist);
    QString album() const { return m_album; }
    void setAlbum(const QString &album);
    qlonglong length() const { return m_length; }
    void setLength(qlonglong length);
    qlonglong position() const { return m_position; }
    void setPosition(qlonglong position);
    bool playing() const { return m_playing; }
    void setPlaying(bool playing);

    bool enabled() const { return m_enabled; }
    bool available() const { return !m_lines.isEmpty(); }
    QString line() const;
    QString previousLine() const;
    QString nextLine() const;
    int current() const { return m_current; }

Q_SIGNALS:
    void songChanged();
    void positionChanged();
    void playingChanged();
    void enabledChanged();
    void linesChanged();
    void currentChanged();

private:
    struct Line {
        qint64 ms;
        QString text;
    };

    void songEdited();
    void lookUp();
    void searchFallback(const QString &cacheFile);
    void finish(const QString &cacheFile, const QString &lrc);
    void setLines(const QList<Line> &lines);
    void tick();
    qint64 nowMs() const;
    QString cachePath() const;
    void readSetting();
    static QList<Line> parse(const QString &lrc);
    static QString textAt(const QList<Line> &lines, int index);

    QString m_title;
    QString m_artist;
    QString m_album;
    qlonglong m_length = 0;
    qlonglong m_position = 0;
    bool m_playing = false;
    bool m_enabled = true;

    QList<Line> m_lines;
    int m_current = -1;
    QElapsedTimer m_since; // since the position was last reported
    QTimer m_ticker;
    QTimer m_settle; // the song's fields arrive one by one: wait for them all
    QString m_song;  // the song being looked up or shown, as a key

    KSharedConfig::Ptr m_config;
    KConfigWatcher::Ptr m_watcher;
    QNetworkAccessManager *m_network = nullptr;
    QPointer<QNetworkReply> m_reply;
};
