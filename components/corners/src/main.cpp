/*
    SPDX-FileCopyrightText: 2026 Vanguard OS contributors

    SPDX-License-Identifier: GPL-3.0-or-later
*/

#include "corners.h"

namespace Vanguard
{

KWIN_EFFECT_FACTORY_SUPPORTED(CornersEffect,
                              "metadata.json",
                              return CornersEffect::supported();)

} // namespace Vanguard

#include "main.moc"
