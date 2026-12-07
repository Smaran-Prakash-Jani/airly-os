// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#include "button.h"
#include "decoration.h"

#include <KPluginFactory>

K_PLUGIN_FACTORY_WITH_JSON(VanguardDecorationFactory, "metadata.json", registerPlugin<Vanguard::Decoration>(); registerPlugin<Vanguard::Button>();)

#include "plugin.moc"
