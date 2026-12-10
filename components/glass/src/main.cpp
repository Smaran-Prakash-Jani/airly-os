/*
    SPDX-FileCopyrightText: 2021 Vlad Zahorodnii <vlad.zahorodnii@kde.org>
    SPDX-FileCopyrightText: 2026 Airly OS contributors

    SPDX-License-Identifier: GPL-3.0-or-later
*/

#include "glass.h"

namespace Airly
{

KWIN_EFFECT_FACTORY_SUPPORTED_ENABLED(GlassEffect,
                                      "metadata.json",
                                      return GlassEffect::supported();
                                      ,
                                      return GlassEffect::enabledByDefault();)

} // namespace Airly

#include "main.moc"
