// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include "microphonewatch.h"

#include <PulseAudioQt/Context>
#include <PulseAudioQt/Source>
#include <PulseAudioQt/SourceOutput>

#include <algorithm>

using PulseAudioQt::Context;

MicrophoneWatch::MicrophoneWatch(QObject *parent)
    : QObject(parent)
{
    Context *context = Context::instance();
    connect(context, &Context::sourceOutputAdded, this, &MicrophoneWatch::follow);
    connect(context, &Context::sourceOutputRemoved, this, &MicrophoneWatch::update, Qt::QueuedConnection);
    connect(context, &Context::sourceAdded, this, &MicrophoneWatch::update, Qt::QueuedConnection);
    const auto streams = context->sourceOutputs();
    for (PulseAudioQt::SourceOutput *stream : streams) {
        follow(stream);
    }
}

bool MicrophoneWatch::inUse() const
{
    return m_inUse;
}

void MicrophoneWatch::follow(PulseAudioQt::SourceOutput *stream)
{
    connect(stream, &PulseAudioQt::Stream::corkedChanged, this, &MicrophoneWatch::update);
    connect(stream, &PulseAudioQt::Stream::virtualStreamChanged, this, &MicrophoneWatch::update);
    connect(stream, &PulseAudioQt::Stream::deviceIndexChanged, this, &MicrophoneWatch::update);
    update();
}

void MicrophoneWatch::update()
{
    const auto streams = Context::instance()->sourceOutputs();
    const auto sources = Context::instance()->sources();
    const bool inUse = std::any_of(streams.cbegin(), streams.cend(), [&sources](const PulseAudioQt::SourceOutput *stream) {
        if (stream->isCorked() || stream->isVirtualStream()) {
            return false;
        }
        const auto source = std::find_if(sources.cbegin(), sources.cend(), [stream](const PulseAudioQt::Source *source) {
            return source->index() == stream->deviceIndex();
        });
        // A speaker's "monitor" hands out what it plays: a screen recording with sound, say.
        return source != sources.cend() && !(*source)->name().endsWith(QLatin1String(".monitor"));
    });
    if (inUse != m_inUse) {
        m_inUse = inUse;
        Q_EMIT inUseChanged();
    }
}
