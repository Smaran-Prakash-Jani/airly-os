/*
    SPDX-FileCopyrightText: 2026 Airly OS contributors

    SPDX-License-Identifier: GPL-3.0-or-later
*/

#include "corners.h"

namespace Airly
{

KWIN_EFFECT_FACTORY_SUPPORTED(CornersEffect,
                              "metadata.json",
                              return CornersEffect::supported();)

} // namespace Airly

#include "main.moc"
