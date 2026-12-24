// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#pragma once

#include <QObject>
#include <QProcess>
#include <QQmlEngine>
#include <QUrl>
#include <QVariantMap>

// Runs the benchmark's engine and passes on what it says: one JSON object a line (see tell() in
// engine/airly-benchmark.py). Reports go to Documents/Airly Benchmark, one folder for each run.
class Bench : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(bool running READ running NOTIFY runningChanged)
    /// The part being run: key, title, seconds, say, step, steps.
    Q_PROPERTY(QVariantMap part READ part NOTIFY partChanged)
    /// The latest readings: done (0 to 1), cpu, gpu, cpuTemp, gpuTemp.
    Q_PROPERTY(QVariantMap reading READ reading NOTIFY readingChanged)
    /// The last run's outcome: state, text, notes, levels, report, folder; empty before the first.
    Q_PROPERTY(QVariantMap result READ result NOTIFY resultChanged)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)
    /// Earlier reports, newest first: when, url.
    Q_PROPERTY(QVariantList reports READ reports NOTIFY reportsChanged)

public:
    explicit Bench(QObject *parent = nullptr);
    ~Bench() override;

    bool running() const { return m_process.state() != QProcess::NotRunning; }
    QVariantMap part() const { return m_part; }
    QVariantMap reading() const { return m_reading; }
    QVariantMap result() const { return m_result; }
    QString error() const { return m_error; }
    QVariantList reports() const { return m_reports; }

    Q_INVOKABLE void start(bool quick);
    Q_INVOKABLE void stop();
    /// Back to the first page.
    Q_INVOKABLE void clear();
    Q_INVOKABLE void openReport();
    Q_INVOKABLE void openFolder();

Q_SIGNALS:
    void runningChanged();
    void partChanged();
    void readingChanged();
    void resultChanged();
    void errorChanged();
    void reportsChanged();

private:
    void readLines();
    void finished(int code, QProcess::ExitStatus status);
    void readReports();
    void setError(const QString &error);
    static QString folder();

    QProcess m_process;
    QVariantMap m_part;
    QVariantMap m_reading;
    QVariantMap m_result;
    QVariantList m_reports;
    QString m_error;
    bool m_stopped = false;
};
