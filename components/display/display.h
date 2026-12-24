/*
    The Airly OS Advanced Display page: how large everything looks on each screen (like a Mac's
    "Larger Text ... More Space"), and its picture: contrast, gamma, saturation, colour temperature
    and colour balance. Every change applies straight away.

    The picture is a colour profile made for the screen: KWin loads it and puts its curves into the
    display hardware's gamma table, so it costs nothing while you work, and Night Light still works
    on top of it.

    SPDX-FileCopyrightText: 2026 Airly OS contributors
    SPDX-License-Identifier: GPL-3.0-or-later
*/

#pragma once

#include <KQuickConfigModule>
#include <KSharedConfig>

#include <QJsonObject>

#include <functional>
#include <QList>
#include <QProcess>
#include <QStringList>
#include <QTimer>
#include <QVariantList>

class AirlyDisplay : public KQuickConfigModule
{
    Q_OBJECT

    /// The screens that are on: [{name, label}]
    Q_PROPERTY(QVariantList screens READ screens NOTIFY screensChanged)
    Q_PROPERTY(int screen READ screen WRITE setScreen NOTIFY screenChanged)

    /// Text size choices for the screen, from Larger Text to More Space:
    /// [{scale, width, height, recommended}]
    Q_PROPERTY(QVariantList sizes READ sizes NOTIFY screenChanged)
    Q_PROPERTY(double scale READ scale NOTIFY screenChanged)

    // Picture, per screen. Percentages unless noted.
    Q_PROPERTY(int contrast READ contrast WRITE setContrast NOTIFY pictureChanged)       // 50..150
    Q_PROPERTY(int gamma READ gamma WRITE setGamma NOTIFY pictureChanged)                // 160..280 = 1.60..2.80
    Q_PROPERTY(int saturation READ saturation WRITE setSaturation NOTIFY pictureChanged) // 50..180
    Q_PROPERTY(int warmth READ warmth WRITE setWarmth NOTIFY pictureChanged)             // -100 warm .. 100 cool
    Q_PROPERTY(int red READ red WRITE setRed NOTIFY pictureChanged)                      // 50..100
    Q_PROPERTY(int green READ green WRITE setGreen NOTIFY pictureChanged)
    Q_PROPERTY(int blue READ blue WRITE setBlue NOTIFY pictureChanged)
    /// Index into presets(), or -1 when the values match none of them (Custom).
    Q_PROPERTY(int preset READ preset NOTIFY pictureChanged)
    Q_PROPERTY(QStringList presets READ presets CONSTANT)
    Q_PROPERTY(bool standard READ standard NOTIFY pictureChanged)
    /// Set when the screen could not take the picture (kscreen-doctor failed).
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)

public:
    AirlyDisplay(QObject *parent, const KPluginMetaData &data);

    void load() override;

    QVariantList screens() const;
    int screen() const;
    void setScreen(int index);

    QVariantList sizes() const;
    double scale() const;
    Q_INVOKABLE void setScale(double scale);

    int contrast() const;
    void setContrast(int value);
    int gamma() const;
    void setGamma(int value);
    int saturation() const;
    void setSaturation(int value);
    int warmth() const;
    void setWarmth(int value);
    int red() const;
    void setRed(int value);
    int green() const;
    void setGreen(int value);
    int blue() const;
    void setBlue(int value);

    int preset() const;
    QStringList presets() const;
    bool standard() const;
    Q_INVOKABLE void applyPreset(int index);
    Q_INVOKABLE void reset();

    QString error() const;

    /// A Mac-like scale for a screen: about 120 logical pixels per inch on a laptop's own screen,
    /// 110 on a monitor (as a MacBook and a Studio Display look by default), in quarter steps.
    /// Same rule as /usr/libexec/airly/display-scale.
    static double recommendedScale(bool internal, double widthMm, double heightMm, int widthPx, int heightPx);

Q_SIGNALS:
    void screensChanged();
    void screenChanged();
    void pictureChanged();
    void errorChanged();

private:
    struct Picture {
        int contrast = 100;
        int gamma = 220;
        int saturation = 100;
        int warmth = 0;
        int red = 100;
        int green = 100;
        int blue = 100;
        bool operator==(const Picture &) const = default;
    };
    struct Screen {
        QString name;
        QString label;
        bool internal = false;
        double scale = 1;
        int widthPx = 0;
        int heightPx = 0;
        double widthMm = 0;
        double heightMm = 0;
        Picture picture;
    };

    /// Asks kscreen-doctor for the screens; showScreens() takes its answer.
    void readScreens();
    void showScreens(const QByteArray &answer);
    Picture &current();
    const Picture &current() const;
    void changePicture(const std::function<void(Picture &)> &change);
    void savePicture();
    /// Writes the profile for the screen and hands it to KWin (or goes back to plain sRGB).
    void applyPicture();
    QString writeProfile(const Screen &screen);
    void runDoctor(const QStringList &arguments);
    void setError(const QString &error);

    static const QList<std::pair<QString, Picture>> &presetList();

    QList<Screen> m_screens;
    int m_screen = 0;
    KSharedConfig::Ptr m_config;
    QTimer m_applyTimer;
    QProcess *m_reader = nullptr;
    QProcess *m_doctor = nullptr;
    QStringList m_pendingDoctor;
    QString m_error;
    int m_profileSerial = 0;
};
