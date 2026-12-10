// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include "button.h"
#include "decoration.h"

#include <KPluginFactory>

K_PLUGIN_FACTORY_WITH_JSON(AirlyDecorationFactory, "metadata.json", registerPlugin<Airly::Decoration>(); registerPlugin<Airly::Button>();)

#include "plugin.moc"
