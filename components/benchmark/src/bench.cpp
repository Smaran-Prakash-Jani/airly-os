// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include "bench.h"

#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QStandardPaths>

using namespace Qt::StringLiterals;

Bench::Bench(QObject *parent)
    : QObject(parent)
{
    m_process.setProcessChannelMode(QProcess::ForwardedErrorChannel);
    connect(&m_process, &QProcess::readyReadStandardOutput, this, &Bench::readLines);
    connect(&m_process, &QProcess::stateChanged, this, &Bench::runningChanged);
    connect(&m_process, &QProcess::finished, this, &Bench::finished);
    connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            setError(tr("The benchmark could not start: %1").arg(m_process.errorString()));
        }
    });
    readReports();
}

Bench::~Bench()
{
    // The engine stops the load and closes its test windows when it is asked to end.
    m_process.disconnect(this);
    if (running()) {
        m_process.terminate();
        m_process.waitForFinished(4000);
    }
}

QString Bench::folder()
{
    return QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation) + u"/Airly Benchmark"_s;
}

void Bench::start(bool quick)
{
    if (running()) {
        return;
    }
    clear();
    m_stopped = false;
    QStringList arguments{u"-B"_s, QStringLiteral(ENGINE), u"--events"_s, u"--reports"_s, folder()};
    if (quick) {
        arguments.append(u"--quick"_s);
    }
    m_process.start(u"python3"_s, arguments);
}

void Bench::stop()
{
    if (!running()) {
        return;
    }
    m_stopped = true;
    m_process.terminate();
}

void Bench::clear()
{
    m_part.clear();
    m_reading.clear();
    m_result.clear();
    setError({});
    Q_EMIT partChanged();
    Q_EMIT readingChanged();
    Q_EMIT resultChanged();
}

void Bench::readLines()
{
    while (m_process.canReadLine()) {
        const QVariantMap line = QJsonDocument::fromJson(m_process.readLine()).object().toVariantMap();
        const QString event = line.value(u"event"_s).toString();
        if (event == "phase"_L1) {
            m_part = line;
            m_reading.clear();
            Q_EMIT partChanged();
            Q_EMIT readingChanged();
        } else if (event == "tick"_L1) {
            m_reading = line;
            Q_EMIT readingChanged();
        } else if (event == "done"_L1) {
            m_result = line;
            Q_EMIT resultChanged();
        }
    }
}

void Bench::finished(int code, QProcess::ExitStatus status)
{
    readLines();
    if (m_result.isEmpty() && !m_stopped) {
        setError(tr("The benchmark ended early, so there is no report (code %1).").arg(status == QProcess::NormalExit ? code : -1));
    }
    readReports();
}

void Bench::setError(const QString &error)
{
    if (error != m_error) {
        m_error = error;
        Q_EMIT errorChanged();
    }
}

void Bench::readReports()
{
    m_reports.clear();
    const QDir dir(folder());
    const QStringList runs = dir.entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name | QDir::Reversed);
    for (const QString &run : runs) {
        const QString report = dir.filePath(run + u"/report.html"_s);
        const QDateTime when = QDateTime::fromString(run, u"yyyy-MM-dd_HH-mm-ss"_s);
        if (when.isValid() && QFile::exists(report)) {
            m_reports.append(QVariantMap{{u"when"_s, QLocale().toString(when, QLocale::ShortFormat)}, {u"url"_s, QUrl::fromLocalFile(report)}});
        }
        if (m_reports.size() == 5) {
            break;
        }
    }
    Q_EMIT reportsChanged();
}

void Bench::openReport()
{
    QDesktopServices::openUrl(QUrl::fromLocalFile(m_result.value(u"report"_s).toString()));
}

void Bench::openFolder()
{
    QDesktopServices::openUrl(QUrl::fromLocalFile(m_result.value(u"folder"_s, folder()).toString()));
}
