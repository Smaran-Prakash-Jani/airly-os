/*
    SPDX-FileCopyrightText: 2021 Vlad Zahorodnii <vlad.zahorodnii@kde.org>
    SPDX-FileCopyrightText: 2026 Vanguard OS contributors

    SPDX-License-Identifier: GPL-3.0-or-later
*/

#include "glass.h"

namespace Vanguard
{

KWIN_EFFECT_FACTORY_SUPPORTED_ENABLED(GlassEffect,
                                      "metadata.json",
                                      return GlassEffect::supported();
                                      ,
                                      return GlassEffect::enabledByDefault();)

} // namespace Vanguard

#include "main.moc"
