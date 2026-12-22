/*
    Airly Glass: the one glass material of Airly OS.

    It takes the place of KWin's Blur (and Background Contrast) effect, so every panel, menu,
    popup and app that asks for blur gets glass. Per frame it does exactly what blur does
    (copy the area behind, dual Kawase down/up-sampling), and then draws one combined pass:
    rounded shape with anti-aliased edges, saturation, edge refraction and a slight colour split,
    fine grain. On the navigation layer (dock, menu bar, menus, popups, notifications) a thin lit
    rim is drawn over the window afterwards.

    Based on KWin's Blur effect (Plasma 6.8):
    SPDX-FileCopyrightText: 2010 Fredrik Höglund <fredrik@kde.org>
    SPDX-FileCopyrightText: 2011 Philipp Knechtges <philipp-dev@knechtges.com>
    SPDX-FileCopyrightText: 2018 Alex Nemeth <alex.nemeth329@gmail.com>
    SPDX-FileCopyrightText: 2026 Airly OS contributors

    SPDX-License-Identifier: GPL-3.0-or-later
*/

#include "glass.h"
// KConfigSkeleton
#include "glassconfig.h"

#include "core/rendertarget.h"
#include "core/output.h"
#include "core/pixelgrid.h"
#include "core/renderviewport.h"
#include "effect/effecthandler.h"
#include "opengl/eglcontext.h"
#include "opengl/glplatform.h"
#include "opengl/glrendertimequery.h"
#include "scene/backgroundeffectitem.h"
#include "scene/decorationitem.h"
#include "scene/scene.h"
#include "scene/surfaceitem.h"
#include "scene/windowitem.h"
#include "wayland/backgroundeffect_v1.h"
#include "wayland/display.h"
#include "wayland/surface.h"
#include "wayland_server.h"
#include "window.h"

#if KWIN_BUILD_X11
#include "utils/xcbutils.h"
#include "x11window.h"
#endif

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QMatrix4x4>
#include <QWindow>

#include <KConfigGroup>
#include <KSharedConfig>
#include <KDecoration3/Decoration>

#include <algorithm>
#include <limits>
#include <cmath>
#include <span>

Q_LOGGING_CATEGORY(AIRLY_GLASS, "airly.glass", QtInfoMsg)

static void ensureResources()
{
    Q_INIT_RESOURCE(glass);
}

namespace Airly
{

static const QByteArray s_blurAtomName = QByteArrayLiteral("_KDE_NET_WM_BLUR_BEHIND_REGION");

static const QString s_ppdService = QStringLiteral("net.hadess.PowerProfiles");
static const QString s_ppdPath = QStringLiteral("/net/hadess/PowerProfiles");
static const QString s_upowerPpdService = QStringLiteral("org.freedesktop.UPower.PowerProfiles");
static const QString s_upowerPpdPath = QStringLiteral("/org/freedesktop/UPower/PowerProfiles");
static const QString s_propertiesInterface = QStringLiteral("org.freedesktop.DBus.Properties");

static QMatrix4x4 colorTransformMatrix(qreal saturation, qreal contrast)
{
    QMatrix4x4 saturationMatrix;
    QMatrix4x4 contrastMatrix;

    if (!qFuzzyCompare(saturation, 1.0)) {
        const qreal rval = (1.0 - saturation) * 0.2126;
        const qreal gval = (1.0 - saturation) * 0.7152;
        const qreal bval = (1.0 - saturation) * 0.0722;

        saturationMatrix = QMatrix4x4(rval + saturation, rval, rval, 0.0,
                                      gval, gval + saturation, gval, 0.0,
                                      bval, bval, bval + saturation, 0.0,
                                      0.0, 0.0, 0.0, 1.0);
    }

    if (!qFuzzyCompare(contrast, 1.0)) {
        const float transl = (1.0 - contrast) / 2.0;

        contrastMatrix = QMatrix4x4(contrast, 0.0, 0.0, 0.0,
                                    0.0, contrast, 0.0, 0.0,
                                    0.0, 0.0, contrast, 0.0,
                                    transl, transl, transl, 1.0);
    }

    return contrastMatrix * saturationMatrix;
}

GlassEffect::GlassEffect()
{
    GlassConfig::instance(effects->config());
    ensureResources();

    auto load = [](const QString &vertex, const QString &fragment) {
        return ShaderManager::instance()->generateShaderFromFile(ShaderTrait::MapTexture,
                                                                 QStringLiteral(":/effects/airly_glass/shaders/") + vertex,
                                                                 QStringLiteral(":/effects/airly_glass/shaders/") + fragment);
    };

    m_downsamplePass.shader = load(QStringLiteral("vertex.vert"), QStringLiteral("downsample.frag"));
    if (!m_downsamplePass.shader) {
        qCWarning(AIRLY_GLASS) << "Failed to load the downsampling shader";
        return;
    }
    m_downsamplePass.mvpMatrixLocation = m_downsamplePass.shader->uniformLocation("modelViewProjectionMatrix");
    m_downsamplePass.offsetLocation = m_downsamplePass.shader->uniformLocation("offset");
    m_downsamplePass.halfpixelLocation = m_downsamplePass.shader->uniformLocation("halfpixel");

    m_upsamplePass.shader = load(QStringLiteral("vertex.vert"), QStringLiteral("upsample.frag"));
    if (!m_upsamplePass.shader) {
        qCWarning(AIRLY_GLASS) << "Failed to load the upsampling shader";
        return;
    }
    m_upsamplePass.mvpMatrixLocation = m_upsamplePass.shader->uniformLocation("modelViewProjectionMatrix");
    m_upsamplePass.offsetLocation = m_upsamplePass.shader->uniformLocation("offset");
    m_upsamplePass.halfpixelLocation = m_upsamplePass.shader->uniformLocation("halfpixel");

    m_glassPass.shader = load(QStringLiteral("shape.vert"), QStringLiteral("glass.frag"));
    if (!m_glassPass.shader) {
        qCWarning(AIRLY_GLASS) << "Failed to load the glass shader";
        return;
    }
    m_glassPass.mvpMatrixLocation = m_glassPass.shader->uniformLocation("modelViewProjectionMatrix");
    m_glassPass.colorMatrixLocation = m_glassPass.shader->uniformLocation("colorMatrix");
    m_glassPass.offsetLocation = m_glassPass.shader->uniformLocation("offset");
    m_glassPass.halfpixelLocation = m_glassPass.shader->uniformLocation("halfpixel");
    m_glassPass.boxLocation = m_glassPass.shader->uniformLocation("box");
    m_glassPass.radiusLocation = m_glassPass.shader->uniformLocation("cornerRadius");
    m_glassPass.opacityLocation = m_glassPass.shader->uniformLocation("opacity");
    m_glassPass.edgeWidthLocation = m_glassPass.shader->uniformLocation("edgeWidth");
    m_glassPass.refractionLocation = m_glassPass.shader->uniformLocation("refraction");
    m_glassPass.dispersionLocation = m_glassPass.shader->uniformLocation("dispersion");
    m_glassPass.grainLocation = m_glassPass.shader->uniformLocation("grain");
    m_glassPass.texSizeLocation = m_glassPass.shader->uniformLocation("textureSize");
    m_glassPass.sharpLocation = m_glassPass.shader->uniformLocation("sharpUnit");
    m_glassPass.clarityLocation = m_glassPass.shader->uniformLocation("clarity");
    m_glassPass.coverageLocation = m_glassPass.shader->uniformLocation("coverageUnit");
    m_glassPass.coveredLocation = m_glassPass.shader->uniformLocation("covered");
    m_glassPass.coverageMapLocation = m_glassPass.shader->uniformLocation("coverageMap");
    m_glassPass.coverageEdgeLocation = m_glassPass.shader->uniformLocation("coverageEdge");

    m_rimPass.shader = load(QStringLiteral("shape.vert"), QStringLiteral("rim.frag"));
    if (!m_rimPass.shader) {
        qCWarning(AIRLY_GLASS) << "Failed to load the rim shader";
        return;
    }
    m_rimPass.mvpMatrixLocation = m_rimPass.shader->uniformLocation("modelViewProjectionMatrix");
    m_rimPass.boxLocation = m_rimPass.shader->uniformLocation("box");
    m_rimPass.radiusLocation = m_rimPass.shader->uniformLocation("cornerRadius");
    m_rimPass.opacityLocation = m_rimPass.shader->uniformLocation("opacity");
    m_rimPass.rimLocation = m_rimPass.shader->uniformLocation("rimStrength");
    m_rimPass.scaleLocation = m_rimPass.shader->uniformLocation("scale");
    m_rimPass.outlineLocation = m_rimPass.shader->uniformLocation("outline");
    m_rimPass.glowLocation = m_rimPass.shader->uniformLocation("glow");

    // Liquid Clear draws a redirected window through this shader (KWin's own vertex shader).
    m_clearPass.shader = ShaderManager::instance()->generateShaderFromFile(ShaderTrait::MapTexture, QString(),
                                                                           QStringLiteral(":/effects/airly_glass/shaders/clear.frag"));
    if (m_clearPass.shader) {
        m_clearPass.keyCountLocation = m_clearPass.shader->uniformLocation("keyCount");
        m_clearPass.clarityLocation = m_clearPass.shader->uniformLocation("clarity");
        m_clearPass.terminalBaseLocation = m_clearPass.shader->uniformLocation("terminalBase");
        m_clearPass.terminalTargetLocation = m_clearPass.shader->uniformLocation("terminalTarget");
        m_clearPass.beforeLocation = m_clearPass.shader->uniformLocation("beforeUnit");
        m_clearPass.beforeMapLocation = m_clearPass.shader->uniformLocation("beforeMap");
        m_clearPass.beforeShareLocation = m_clearPass.shader->uniformLocation("beforeShare");
        for (int i = 0; i < MaxClearKeys; ++i) {
            m_clearPass.keyLocations[i] = m_clearPass.shader->uniformLocation(QByteArray("keys[" + QByteArray::number(i) + "]").constData());
            m_clearPass.inkLocations[i] = m_clearPass.shader->uniformLocation(QByteArray("inks[" + QByteArray::number(i) + "]").constData());
            m_clearPass.weightLocations[i] = m_clearPass.shader->uniformLocation(QByteArray("weights[" + QByteArray::number(i) + "]").constData());
        }
    } else {
        qCWarning(AIRLY_GLASS) << "Failed to load the Liquid Clear shader; app windows stay solid";
    }

    // The colour scheme's background colours are what turns see-through; follow light and dark.
    KSharedConfig::Ptr globals = KSharedConfig::openConfig(QStringLiteral("kdeglobals"));
    readClearColors();
    m_colorWatcher = KConfigWatcher::create(globals);
    // Switching light and dark does not always mark the colour groups as changed, so any change
    // to kdeglobals, KDE's palette broadcast and KWin's own reload (reconfigure) all re-read them.
    connect(m_colorWatcher.data(), &KConfigWatcher::configChanged, this, &GlassEffect::clearColorsChanged);
    QDBusConnection::sessionBus().connect(QString(), QStringLiteral("/KGlobalSettings"), QStringLiteral("org.kde.KGlobalSettings"),
                                          QStringLiteral("notifyChange"), this, SLOT(clearColorsChanged()));

    initStrengthValues();
    reconfigure(ReconfigureAll);

    // Power saver lowers glass to Subtle. tuned-ppd and power-profiles-daemon both speak these names.
    auto bus = QDBusConnection::systemBus();
    bus.connect(s_ppdService, s_ppdPath, s_propertiesInterface, QStringLiteral("PropertiesChanged"),
                this, SLOT(powerProfileChanged(QString,QVariantMap,QStringList)));
    bus.connect(s_upowerPpdService, s_upowerPpdPath, s_propertiesInterface, QStringLiteral("PropertiesChanged"),
                this, SLOT(powerProfileChanged(QString,QVariantMap,QStringList)));
    readPowerProfile();

#if KWIN_BUILD_X11
    if (effects->xcbConnection()) {
        net_wm_blur_region = effects->announceSupportProperty(s_blurAtomName, this);
    }
#endif

    waylandServer()->backgroundEffectManager()->addBlurCapability();

    connect(effects, &EffectsHandler::windowAdded, this, &GlassEffect::slotWindowAdded);
    connect(effects, &EffectsHandler::windowDeleted, this, &GlassEffect::slotWindowDeleted);
    connect(effects, &EffectsHandler::viewRemoved, this, &GlassEffect::slotViewRemoved);
#if KWIN_BUILD_X11
    connect(effects, &EffectsHandler::propertyNotify, this, &GlassEffect::slotPropertyNotify);
    connect(effects, &EffectsHandler::xcbConnectionChanged, this, [this]() {
        net_wm_blur_region = effects->announceSupportProperty(s_blurAtomName, this);
    });
#endif

    const auto stackingOrder = effects->stackingOrder();
    for (EffectWindow *window : stackingOrder) {
        slotWindowAdded(window);
    }

    m_timingReported = std::chrono::steady_clock::now();
    m_valid = true;
}

GlassEffect::~GlassEffect()
{
    waylandServer()->backgroundEffectManager()->removeBlurCapability();
}

void GlassEffect::initStrengthValues()
{
    // Same evenly distributed strength table as KWin's blur: every step picks a number of
    // down-sampling iterations and an offset that stays free of artifacts for it.
    const int steps = 15;
    int remaining = steps;

    // {minOffset, maxOffset, expandSize}
    m_offsets.append({1.0, 2.0, 10}); // 1/2
    m_offsets.append({2.0, 3.0, 20}); // 1/4
    m_offsets.append({2.0, 5.0, 50}); // 1/8
    m_offsets.append({3.0, 8.0, 150}); // 1/16

    float offsetSum = 0;
    for (const auto &o : std::as_const(m_offsets)) {
        offsetSum += o.maxOffset - o.minOffset;
    }

    for (int i = 0; i < m_offsets.size(); i++) {
        int iterations = std::ceil((m_offsets[i].maxOffset - m_offsets[i].minOffset) / offsetSum * steps);
        remaining -= iterations;
        if (remaining < 0) {
            iterations += remaining;
        }
        const float difference = m_offsets[i].maxOffset - m_offsets[i].minOffset;
        for (int j = 1; j <= iterations; j++) {
            m_strengthValues.append({i + 1, m_offsets[i].minOffset + (difference / iterations) * j});
        }
    }
}

void GlassEffect::reconfigure(ReconfigureFlags flags)
{
    Q_UNUSED(flags)
    GlassConfig::self()->read();

    m_level = GlassConfig::level() <= 1 ? Level::Subtle : Level::Full;
    m_followPowerSaver = GlassConfig::followPowerSaver();
    m_timing = GlassConfig::gpuTiming();

    const auto blurLevel = [this](int setting) {
        const int strength = std::clamp(setting, 1, int(m_strengthValues.size())) - 1;
        const size_t iterations = m_strengthValues[strength].iteration;
        return BlurLevel{iterations, m_strengthValues[strength].offset, m_offsets[iterations - 1].expandSize};
    };
    m_frosted = blurLevel(GlassConfig::strength());
    m_liquid = blurLevel(GlassConfig::liquidStrength());

    m_colorMatrix = colorTransformMatrix(GlassConfig::saturation() / 100.0, GlassConfig::contrast() / 100.0);
    m_rimStrength = GlassConfig::rimStrength() / 100.0f;
    m_liquidClarity = std::clamp(GlassConfig::liquidClarity(), 0, 100) / 100.0f;
    m_grain = GlassConfig::grain() / 1000.0f;

    // The genie (Magic Lamp) runs this long; the glass waits for it.
    const KConfigGroup lamp = effects->config()->group(QStringLiteral("Effect-magiclamp"));
    // (Worked out as the genie does: its own time, by the animation speed that is set.)
    const int lampTime = lamp.readEntry(QStringLiteral("AnimationDuration"), 0);
    m_genieDuration = animationTime(std::chrono::milliseconds(lampTime > 0 ? lampTime : 250));
    m_changeDuration = animationTime(std::chrono::milliseconds(250));

    m_clarity = std::clamp(GlassConfig::windowClarity(), 0, 100) / 100.0f;
    // As before Terminal > Transparency... existed: 80 % solid at the default Liquid Clear (50).
    const double terminal = GlassConfig::terminalOpacity();
    m_terminalOpacity = terminal >= 0 ? std::clamp(float(terminal), 0.1f, 1.0f) : 1.0f - m_clarity * 0.4f;
    m_clearExclude = GlassConfig::clearExclude();
    m_clearExcludeFullScreen = GlassConfig::clearExcludeFullScreen();
    m_cardGlass.clear();
    const QStringList cards = GlassConfig::cardGlass();
    for (const QString &entry : cards) {
        // "class:side,top,radius" or "class<=width:side,top,radius"
        const qsizetype colon = entry.lastIndexOf(QLatin1Char(':'));
        const QStringList numbers = entry.mid(colon + 1).split(QLatin1Char(','));
        if (colon <= 0 || numbers.size() != 3) {
            continue;
        }
        bool ok[4] = {true, true, true, true};
        CardGlass card;
        QString key = entry.left(colon);
        if (const qsizetype at = key.indexOf(QLatin1String("<=")); at >= 0) {
            card.maxWidth = key.mid(at + 2).toFloat(&ok[3]);
            key.truncate(at);
        }
        card.windowClass = key.trimmed().toLower();
        card.side = numbers[0].toFloat(&ok[0]);
        card.topBottom = numbers[1].toFloat(&ok[1]);
        card.radius = numbers[2].toFloat(&ok[2]);
        if (ok[0] && ok[1] && ok[2] && ok[3] && !card.windowClass.isEmpty() && card.side >= 0 && card.topBottom >= 0
            && card.radius >= 0 && card.maxWidth >= 0) {
            m_cardGlass.append(card);
        }
    }
    m_menuBarBackground = GlassConfig::menuBarBackground();
    readClearColors();
    uploadClearUniforms();
    if (m_valid) {
        const auto stackingOrder = effects->stackingOrder();
        for (EffectWindow *window : stackingOrder) {
            updateClear(window);
        }
    }

    for (auto &[window, data] : m_windows) {
        data.item->setPixelsToExpandRepaintsBelowOpaqueRegions(blurOf(data).expandSize);
    }

    effects->addRepaintFull();
}

void GlassEffect::readPowerProfile()
{
    auto ask = [this](const QString &service, const QString &path, const QString &interface, auto fallback) {
        QDBusMessage message = QDBusMessage::createMethodCall(service, path, s_propertiesInterface, QStringLiteral("Get"));
        message << interface << QStringLiteral("ActiveProfile");
        auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(message), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, fallback](QDBusPendingCallWatcher *self) {
            QDBusPendingReply<QDBusVariant> reply = *self;
            self->deleteLater();
            if (reply.isError()) {
                fallback();
                return;
            }
            const bool saver = reply.value().variant().toString() == QLatin1String("power-saver");
            if (saver != m_powerSaver) {
                m_powerSaver = saver;
                effects->addRepaintFull();
            }
        });
    };
    ask(s_upowerPpdService, s_upowerPpdPath, s_upowerPpdService, [ask]() {
        ask(s_ppdService, s_ppdPath, s_ppdService, []() {});
    });
}

void GlassEffect::powerProfileChanged(const QString &interface, const QVariantMap &changed, const QStringList &invalidated)
{
    Q_UNUSED(interface)
    Q_UNUSED(invalidated)
    const auto it = changed.constFind(QStringLiteral("ActiveProfile"));
    if (it == changed.constEnd()) {
        return;
    }
    const bool saver = it->toString() == QLatin1String("power-saver");
    if (saver != m_powerSaver) {
        m_powerSaver = saver;
        effects->addRepaintFull();
    }
}

GlassEffect::Level GlassEffect::effectiveLevel() const
{
    if (m_followPowerSaver && m_powerSaver) {
        return Level::Subtle;
    }
    return m_level;
}

bool GlassEffect::isMenuBar(const EffectWindow *w)
{
    // Plasma's panel along the top edge of its screen: the menu bar.
    if (!w->isDock() || !w->windowClass().contains(QLatin1String("plasmashell"))) {
        return false;
    }
    const RectF frame = w->frameGeometry();
    const auto *output = w->screen();
    return output && frame.height() < 80 && std::abs(frame.top() - output->geometry().top()) < 1
        && frame.width() >= output->geometry().width() - 1;
}

bool GlassEffect::isNavigationLayer(const EffectWindow *w)
{
    if (w->isDock() || w->isAppletPopup() || w->isMenu() || w->isPopupMenu() || w->isDropdownMenu()
        || w->isComboBox() || w->isTooltip() || w->isNotification() || w->isCriticalNotification()
        || w->isOnScreenDisplay() || w->isPopupWindow()) {
        return true;
    }
    const QString windowClass = w->windowClass();
    return windowClass.contains(QLatin1String("plasmashell")) || windowClass.contains(QLatin1String("krunner"));
}

bool GlassEffect::isLiquid(const EffectWindow *w)
{
    if (w->isMenu() || w->isPopupMenu() || w->isDropdownMenu() || w->isComboBox() || w->isTooltip()
        || w->isNotification() || w->isCriticalNotification() || w->isAppletPopup() || w->isPopupWindow()) {
        return false;
    }
    if (w->isDock() || w->isOnScreenDisplay()) {
        return true;
    }
    // Control Centre is a layer-shell window of plasmashell's, which KWin calls a normal window.
    return w->windowClass().contains(QLatin1String("plasmashell")) && w->isNormalWindow();
}

void GlassEffect::updateGlassRegion(EffectWindow *w)
{
    std::optional<RegionF> content;
    std::optional<RegionF> frame;

#if KWIN_BUILD_X11
    if (net_wm_blur_region != XCB_ATOM_NONE) {
        if (const auto x11Window = qobject_cast<X11Window *>(w->window())) {
            Xcb::Property property(false, x11Window->window(), net_wm_blur_region, XCB_ATOM_CARDINAL, 0, 32768);
            if (const auto cardinals = property.array<uint32_t>()) {
                if (cardinals->size() == 0 || cardinals->size() == 1) {
                    content = RegionF(); // the whole window
                } else if (cardinals->size() % 4 == 0) {
                    RegionF region;
                    for (uint i = 0; i < cardinals->size();) {
                        const int x = (*cardinals)[i++];
                        const int y = (*cardinals)[i++];
                        const int width = (*cardinals)[i++];
                        const int height = (*cardinals)[i++];
                        region += Xcb::fromXNative(Rect(x, y, width, height));
                    }
                    content = region;
                }
            }
        }
    }
#endif

    if (SurfaceInterface *surface = w->surface()) {
        if (!surface->blurRegion().isEmpty()) {
            content = surface->blurRegion();
        }
    }

    if (auto internal = w->internalWindow()) {
        const auto property = internal->property("kwin_blur");
        if (property.isValid()) {
            content = property.value<RegionF>();
        }
    }

    if (const std::optional<RegionF> card = cardGlassRegion(w)) {
        content = card;
    }

    if (w->decorationHasAlpha() && decorationSupportsBlurBehind(w)) {
        frame = decorationGlassRegion(w);
    }

    if (m_clearWindows.contains(w)) {
        content = RegionF(); // the whole window, title bar included (see glassRegion)
    }

    if (content.has_value() || frame.has_value()) {
        GlassWindowData &data = m_windows[w];
        data.content = content;
        data.frame = frame;
        data.material = isNavigationLayer(w);
        data.liquid = isLiquid(w);
        if (!data.item) {
            data.item = std::make_unique<BackgroundEffectItem>(w->windowItem());
        }
        data.item->setPixelsToExpandRepaintsBelowOpaqueRegions(blurOf(data).expandSize);
        data.item->setEffectBoundingRect(glassRegion(w).boundingRect());
    } else if (auto it = m_windows.find(w); it != m_windows.end()) {
        effects->makeOpenGLContextCurrent();
        m_windows.erase(it);
    }
}

std::optional<RegionF> GlassEffect::cardGlassRegion(const EffectWindow *w) const
{
    if (m_cardGlass.isEmpty() || w->decoration() || !(w->isNormalWindow() || w->isDialog())) {
        return std::nullopt;
    }
    const QString windowClass = w->windowClass().toLower();
    const RectF contents = w->contentsRect();
    for (const CardGlass &card : m_cardGlass) {
        if (!windowClass.contains(card.windowClass) || (card.maxWidth > 0 && contents.width() > card.maxWidth)) {
            continue;
        }
        // Relative to the surface, as glassRegion() reads a region given by the client.
        const auto origin = contents.topLeft() + (w->frameGeometry().topLeft() - w->bufferGeometry().topLeft());
        const float width = contents.width() - 2 * card.side;
        const float height = contents.height() - 2 * card.topBottom;
        if (width < 1 || height < 1) {
            return std::nullopt;
        }
        const float left = origin.x() + card.side;
        const float top = origin.y() + card.topBottom;
        const float radius = std::min({card.radius, width / 2, height / 2});
        // A rounded rectangle as horizontal strips, one a pixel high along each corner, the way
        // panels describe theirs: shapeOfRects() finds the box and the radius again from them.
        RegionF region;
        const int steps = int(std::ceil(radius));
        for (int i = 0; i < steps; ++i) {
            const float k = radius - (i + 0.5f);
            const float inset = radius - std::sqrt(std::max(0.0f, radius * radius - k * k));
            region += RectF(left + inset, top + i, width - 2 * inset, 1);
            region += RectF(left + inset, top + height - i - 1, width - 2 * inset, 1);
        }
        region += RectF(left, top + steps, width, height - 2 * steps);
        return region;
    }
    return std::nullopt;
}

void GlassEffect::slotWindowAdded(EffectWindow *w)
{
    // Glass worked out from the window's size follows it. A clear window's used to stay as it was
    // when the window turned clear, so after a resize the wrong part of it was painted again.
    connect(w, &EffectWindow::windowFrameGeometryChanged, this, [this](EffectWindow *window, const RectF &before) {
        if (window->frameGeometry().size() == before.size()) {
            return;
        }
        sizeChanged(window, before);
        if (m_clearWindows.contains(window) || cardGlassRegion(window)) {
            updateGlassRegion(window);
        }
    });
    connect(w, &EffectWindow::windowMaximizedStateChanged, this, &GlassEffect::stateChanged);

    if (SurfaceInterface *surface = w->surface()) {
        m_regionConnections[w] = connect(surface, &SurfaceInterface::blurChanged, this, [this, w]() {
            if (w) {
                updateGlassRegion(w);
            }
        });
    }
    if (auto internal = w->internalWindow()) {
        internal->installEventFilter(this);
    }

    setupDecorationConnections(w);
    connect(w, &EffectWindow::windowDecorationChanged, this, [this, w]() {
        setupDecorationConnections(w);
        updateGlassRegion(w);
    });
    connect(w, &EffectWindow::windowFullScreenChanged, this, [this](EffectWindow *window) {
        updateClear(window);
        stateChanged(window);
    });
    connect(w, &EffectWindow::minimizedChanged, this, [this, w]() {
        // A little longer than the genie, so its last bent frame never gets glass behind it.
        m_genie[w] = std::chrono::steady_clock::now() + m_genieDuration + std::chrono::milliseconds(60);
        m_genieGlass.erase(w);
        m_clearFade.erase(w);
        effects->addRepaintFull();
    });

    updateClear(w); // also works out the glass region
}

void GlassEffect::slotWindowDeleted(EffectWindow *w)
{
    if (auto it = m_clearWindows.find(w); it != m_clearWindows.end()) {
        disconnect(it->second.damaged);
        effects->makeOpenGLContextCurrent();
        m_clearWindows.erase(it);
    }
    m_genie.erase(w);
    m_genieGlass.erase(w);
    m_clearFade.erase(w);
    if (auto it = m_windows.find(w); it != m_windows.end()) {
        effects->makeOpenGLContextCurrent();
        m_windows.erase(it);
    }
    if (auto it = m_regionConnections.find(w); it != m_regionConnections.end()) {
        disconnect(*it);
        m_regionConnections.erase(it);
    }
}

void GlassEffect::slotViewRemoved(KWin::RenderView *view)
{
    for (auto &[window, data] : m_windows) {
        if (auto it = data.render.find(view); it != data.render.end()) {
            effects->makeOpenGLContextCurrent();
            data.render.erase(it);
        }
    }
}

#if KWIN_BUILD_X11
void GlassEffect::slotPropertyNotify(EffectWindow *w, long atom)
{
    if (w && atom == net_wm_blur_region && net_wm_blur_region != XCB_ATOM_NONE) {
        updateGlassRegion(w);
    }
}
#endif

void GlassEffect::setupDecorationConnections(EffectWindow *w)
{
    if (!w->decoration()) {
        return;
    }
    connect(w->decoration(), &KDecoration3::Decoration::blurRegionChanged, this, [this, w]() {
        updateGlassRegion(w);
    });
}

bool GlassEffect::eventFilter(QObject *watched, QEvent *event)
{
    auto internal = qobject_cast<QWindow *>(watched);
    if (internal && event->type() == QEvent::DynamicPropertyChange) {
        auto *propertyEvent = static_cast<QDynamicPropertyChangeEvent *>(event);
        if (propertyEvent->propertyName() == "kwin_blur") {
            if (auto w = effects->findWindow(internal)) {
                updateGlassRegion(w);
            }
        }
    }
    return false;
}

bool GlassEffect::enabledByDefault()
{
    const auto context = effects->openglContext();
    if (!context || context->isSoftwareRenderer()) {
        return false;
    }
    GLPlatform *gl = context->glPlatform();
    if (gl->isIntel() && gl->chipClass() < SandyBridge) {
        return false;
    }
    if (gl->isPanfrost() && gl->chipClass() <= MaliT8XX) {
        return false;
    }
    if (gl->isLima() || gl->isVideoCore4() || gl->isVideoCore3D()) {
        return false;
    }
    return true;
}

bool GlassEffect::supported()
{
    return effects->isOpenGLCompositing();
}

bool GlassEffect::decorationSupportsBlurBehind(const EffectWindow *w) const
{
    return w->decoration() && !w->decoration()->blurRegion().isNull();
}

RegionF GlassEffect::decorationGlassRegion(const EffectWindow *w) const
{
    if (!decorationSupportsBlurBehind(w)) {
        return RegionF();
    }
    const RegionF decorationRegion = RegionF(w->decoration()->rect()) - w->contentsRect();
    return decorationRegion.intersected(RegionF(w->decoration()->blurRegion()));
}

RegionF GlassEffect::glassRegion(EffectWindow *w) const
{
    RegionF region;
    if (m_clearWindows.contains(w)) {
        return RegionF(RectF(QPointF(0, 0), w->frameGeometry().size()));
    }
    if (auto it = m_windows.find(w); it != m_windows.end()) {
        const std::optional<RegionF> &content = it->second.content;
        const std::optional<RegionF> &frame = it->second.frame;
        if (content.has_value()) {
            if (content->isEmpty()) {
                region = w->contentsRect(); // an empty region means the whole window
            } else if (w->decoration()) {
                region = content->translated(w->contentsRect().topLeft()) & w->contentsRect();
            } else {
                // Relative to the surface, which can start outside the frame (client-side shadows)
                region = content->translated(w->bufferGeometry().topLeft() - w->frameGeometry().topLeft()) & w->contentsRect();
            }
            if (frame.has_value()) {
                region += frame.value();
            }
        } else if (frame.has_value()) {
            region = frame.value();
        }
    }
    return region;
}

GlassEffect::ShapeInfo GlassEffect::shapeOf(EffectWindow *w, const RegionF &shape) const
{
    Q_UNUSED(w)
    const auto rects = shape.rects();
    return shapeOfRects(QList<RectF>(rects.begin(), rects.end()));
}

GlassEffect::ShapeInfo GlassEffect::shapeOfRects(const QList<RectF> &rects)
{
    ShapeInfo info;
    if (rects.isEmpty()) {
        return info;
    }
    float left = rects.first().left();
    float top = rects.first().top();
    float right = rects.first().right();
    float bottom = rects.first().bottom();
    for (const RectF &rect : rects) {
        left = std::min<float>(left, rect.left());
        top = std::min<float>(top, rect.top());
        right = std::max<float>(right, rect.right());
        bottom = std::max<float>(bottom, rect.bottom());
    }
    info.box = RectF(left, top, right - left, bottom - top);
    const float width = info.box.width();
    const float height = info.box.height();
    if (width < 1 || height < 1) {
        return info;
    }

    // Panels and popups describe their rounded shape as a region made of horizontal strips, a
    // staircase along the corners. A rounded rectangle has the area of its box minus (4 - pi) r^2
    // at the corners, which gives the radius far more closely than where the steps begin.
    double area = 0;
    for (const RectF &rect : rects) {
        area += double(rect.width()) * rect.height();
    }
    const double cut = std::max(0.0, double(width) * height - area);
    const float radius = std::clamp<float>(std::sqrt(cut / (4.0 - M_PI)), 0.0f, std::min(width, height) / 2.0f);

    // It is one rounded rectangle if the strips run from top to bottom without a gap and every
    // strip ends where the corner's curve is at that height: no holes, notches or pieces sticking
    // out. Clients draw the curve as a coarse polygon (Qt flattens it into a few straight lines),
    // so the ends may be off by a pixel and a half and a little more on large corners.
    const auto inset = [&info, radius](float y) {
        const float top = info.box.top();
        const float bottom = info.box.bottom();
        const float fromEdge = std::max(0.0f, std::min(y - top, bottom - y));
        if (fromEdge >= radius) {
            return 0.0f;
        }
        const float k = radius - fromEdge;
        return radius - std::sqrt(std::max(0.0f, radius * radius - k * k));
    };
    const float tolerance = 1.5f + 0.12f * radius;
    bool simple = true;
    QList<RectF> byTop = rects;
    std::sort(byTop.begin(), byTop.end(), [](const RectF &a, const RectF &b) {
        return a.top() < b.top();
    });
    double covered = info.box.top();
    for (const RectF &rect : std::as_const(byTop)) {
        if (rect.top() > covered + 0.5) {
            simple = false; // a gap: separate pieces
            break;
        }
        covered = std::max<double>(covered, rect.bottom());
    }
    for (const RectF &rect : rects) {
        if (!simple) {
            break;
        }
        const float a = inset(float(rect.top()));
        const float b = inset(float(rect.bottom()));
        const float lo = std::min(a, b) - tolerance;
        const float hi = std::max(a, b) + tolerance;
        const float leftInset = float(rect.left() - info.box.left());
        const float rightInset = float(info.box.right() - rect.right());
        if (leftInset < lo || leftInset > hi || rightInset < lo || rightInset > hi) {
            simple = false;
            break;
        }
    }
    info.simple = simple;
    info.radius = simple ? radius : 0.0f;
    return info;
}

std::vector<GlassEffect::ShapeInfo> GlassEffect::piecesOf(const QList<RectF> &rects, std::vector<int> &owner) const
{
    // Rects that touch or overlap belong to the same piece (union-find, rects swept top to bottom).
    const int count = rects.size();
    std::vector<int> parent(count);
    for (int i = 0; i < count; ++i) {
        parent[i] = i;
    }
    const auto find = [&parent](int i) {
        while (parent[i] != i) {
            parent[i] = parent[parent[i]];
            i = parent[i];
        }
        return i;
    };
    std::vector<int> order(count);
    for (int i = 0; i < count; ++i) {
        order[i] = i;
    }
    std::sort(order.begin(), order.end(), [&rects](int a, int b) {
        return rects[a].top() < rects[b].top();
    });
    std::vector<int> active;
    for (const int i : order) {
        const RectF &rect = rects[i];
        std::erase_if(active, [&rects, &rect](int j) {
            return rects[j].bottom() < rect.top() - 0.5f;
        });
        for (const int j : active) {
            const RectF &other = rects[j];
            if (other.left() < rect.right() && rect.left() < other.right()) {
                parent[find(i)] = find(j);
            }
        }
        active.push_back(i);
    }

    // One shape per piece, worked out the same way as for a whole region.
    std::vector<int> pieceOfRoot(count, -1);
    std::vector<QList<RectF>> pieceRects;
    owner.assign(count, 0);
    for (int i = 0; i < count; ++i) {
        const int root = find(i);
        if (pieceOfRoot[root] < 0) {
            pieceOfRoot[root] = pieceRects.size();
            pieceRects.emplace_back();
        }
        owner[i] = pieceOfRoot[root];
        pieceRects[owner[i]].append(rects[i]);
    }
    std::vector<ShapeInfo> pieces;
    pieces.reserve(pieceRects.size());
    for (const QList<RectF> &piece : pieceRects) {
        pieces.push_back(shapeOfRects(piece));
    }
    return pieces;
}

void GlassEffect::prePaintScreen(ScreenPrePaintData &data)
{
    m_currentView = data.view;
    m_painting = true;
    if (!m_genie.empty()) {
        const auto now = std::chrono::steady_clock::now();
        // On a busy computer the genie can take longer than its time: it says itself when it's done.
        const Effect *lamp = effects->findEffect(QStringLiteral("magiclamp"));
        const bool bending = lamp && lamp->isActive();
        std::erase_if(m_genie, [this, now, bending](const auto &entry) {
            if (entry.second > now || (bending && entry.second + std::chrono::seconds(2) > now)) {
                return false;
            }
            // Drawn solid during the genie (no glass then): it turns clear over a moment.
            if (!entry.first->isMinimized() && m_clearWindows.contains(entry.first) && !m_genieGlass.contains(entry.first)) {
                m_clearFade[entry.first] = now;
            }
            m_genieGlass.erase(entry.first);
            if (auto it = m_windows.find(entry.first); it != m_windows.end()) {
                releaseBent(it->second);
            }
            return true;
        });
        if (m_genie.empty()) {
            effects->addRepaintFull(); // the glass comes back behind the restored window
        }
    }
    if (!m_clearFade.empty()) {
        const auto now = std::chrono::steady_clock::now();
        std::erase_if(m_clearFade, [now](const auto &entry) {
            return now - entry.second > ClearFadeDuration;
        });
    }
    for (auto &[window, glass] : m_windows) {
        if (!m_genie.contains(window) && wobbleReach(window).isEmpty()) {
            releaseBent(glass);
        }
    }
    const auto now = std::chrono::steady_clock::now();
    for (auto &[window, clear] : m_clearWindows) {
        // Kept only for a window that went in or out of full screen or Fill, until it has settled.
        if (clear.before.texture && (!clear.changing || now - *clear.changing >= m_changeDuration)) {
            effects->makeOpenGLContextCurrent();
            clear.before = {};
            clear.changing.reset();
        }
    }
    m_wobbly = effects->isEffectLoaded(QStringLiteral("wobblywindows"));
    const Effect *whole = effects->activeFullScreenEffect();
    m_sliding = whole && whole == effects->findEffect(QStringLiteral("slide"));
    if (m_timing) {
        ++m_frame;
        collectTimings();
    }
    effects->prePaintScreen(data);
}

void GlassEffect::releaseBent(GlassWindowData &glass)
{
    for (auto &[view, render] : glass.render) {
        if (render.genieTexture) {
            effects->makeOpenGLContextCurrent();
            render.genieFramebuffer.reset();
            render.genieTexture.reset();
        }
    }
}

void GlassEffect::postPaintScreen()
{
    for (const auto &[window, since] : m_clearFade) {
        window->addRepaintFull(); // the next step of turning clear
    }
    for (const auto &[window, clear] : m_clearWindows) {
        if (clear.changing) {
            effects->addRepaintFull(); // the next step of the change, and one without it at the end
            break;
        }
    }
    m_painting = false;
    effects->postPaintScreen();
}

float GlassEffect::clearness(EffectWindow *w) const
{
    const auto it = m_clearFade.find(w);
    if (it == m_clearFade.end()) {
        return 1.0f;
    }
    const float t = std::clamp(std::chrono::duration<float>(std::chrono::steady_clock::now() - it->second)
                                   / std::chrono::duration<float>(ClearFadeDuration),
                               0.0f, 1.0f);
    return t * t * (3.0f - 2.0f * t); // eases in and out
}

bool GlassEffect::shouldDraw(const EffectWindow *w, int mask, const WindowPaintData &data, bool bent) const
{
    const bool forced = w->data(WindowForceBlurRole).toBool();
    // Sliding to another Space only moves the windows. KWin marks them for that (forced), but its
    // full-screen animation takes the mark off again when it ends, long before the slide does: the
    // window going full screen lost its glass for the rest of the slide, and flickered.
    if (effects->activeFullScreenEffect() && !forced && !m_sliding) {
        return false;
    }
    if (w->isDesktop()) {
        return false;
    }
    if (!m_menuBarBackground && isMenuBar(w)) {
        return false;
    }
    if (forced) {
        return true;
    }
    // Zooming open or closed, sliding and fading only move, size and fade the window: the glass
    // goes along, so it never pops in at the end. The genie and Airly's wobble bend the window out
    // of shape: drawBent puts the glass behind the bent shape itself (`bent`). KWin's own Wobbly
    // Windows doesn't say where it bends a window to; the glass waits for that.
    if (bent) {
        return true;
    }
    if (m_genie.contains(const_cast<EffectWindow *>(w))) {
        return false;
    }
    const bool affine = !qFuzzyCompare(data.xScale(), 1.0) || !qFuzzyCompare(data.yScale(), 1.0)
        || data.xTranslation() || data.yTranslation();
    if ((mask & PAINT_WINDOW_TRANSFORMED) && !affine && (!m_painting || (m_wobbly && !m_sliding))) {
        return false; // not painting: KWin takes a picture of the window, for a fade of its own
    }
    return true;
}

namespace
{
// What the glass pass worked out, so the rim pass can reuse it after the window is drawn.
struct RimJob
{
    bool draw = false;
    QList<RectF> shape; // device pixels, relative to the background rect
    Rect scaledBackgroundRect;
    QVector4D box;
    QVector4D radius;
    float scale = 1;
    float opacity = 1;
    float rim = 1; ///< brightness of the lit line
    float glow = 1; ///< strength of the light caught inside the edge
};
std::vector<RimJob> s_rimJobs;
}

bool GlassEffect::drawWindow(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, int mask, const Region &deviceRegion, WindowPaintData &data)
{
    s_rimJobs.clear();

    if (m_painting && m_windows.contains(w) && (m_genie.contains(w) || !wobbleReach(w).isEmpty()) && shouldDraw(w, mask, data, true)) {
        return drawBent(renderTarget, viewport, w, mask, deviceRegion, data);
    }

    std::unique_ptr<GLRenderTimeQuery> query;
    if (m_timing && m_windows.contains(w)) {
        query = GLRenderTimeQuery::begin();
    }
    drawGlass(renderTarget, viewport, w, mask, deviceRegion, data);
    if (query) {
        query->end();
        m_pendingQueries.push_back({m_frame, std::move(query)});
    }

    bool painted = true;
    if (const auto clear = m_clearWindows.find(w); clear != m_clearWindows.end() && shouldDraw(w, mask, data) && refresh(w, clear->second)) {
        drawClear(renderTarget, viewport, w, deviceRegion, data, clear->second);
    } else {
        // Solid while the genie bends it, if drawBent couldn't take it: no glass behind it then.
        painted = effects->drawWindow(renderTarget, viewport, w, mask, deviceRegion, data);
    }

    if (!s_rimJobs.empty()) {
        if (m_timing) {
            query = GLRenderTimeQuery::begin();
        }
        drawRim(viewport, w, data);
        if (query) {
            query->end();
            m_pendingQueries.push_back({m_frame, std::move(query)});
        }
    }
    return painted;
}

static void appendQuad(std::span<GLVertex2D> map, size_t &index, const RectF &rect, float width, float height)
{
    const float x0 = rect.left();
    const float y0 = rect.top();
    const float x1 = rect.right();
    const float y1 = rect.bottom();
    const float u0 = x0 / width;
    const float v0 = 1.0f - y0 / height;
    const float u1 = x1 / width;
    const float v1 = 1.0f - y1 / height;

    map[index++] = GLVertex2D{.position = QVector2D(x0, y0), .texcoord = QVector2D(u0, v0)};
    map[index++] = GLVertex2D{.position = QVector2D(x1, y1), .texcoord = QVector2D(u1, v1)};
    map[index++] = GLVertex2D{.position = QVector2D(x0, y1), .texcoord = QVector2D(u0, v1)};
    map[index++] = GLVertex2D{.position = QVector2D(x0, y0), .texcoord = QVector2D(u0, v0)};
    map[index++] = GLVertex2D{.position = QVector2D(x1, y0), .texcoord = QVector2D(u1, v0)};
    map[index++] = GLVertex2D{.position = QVector2D(x1, y1), .texcoord = QVector2D(u1, v1)};
}

void GlassEffect::drawGlass(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, int mask, const Region &deviceRegion, WindowPaintData &data,
                            GLTexture *coverage, const Rect &coverageArea)
{
    auto it = m_windows.find(w);
    if (it == m_windows.end()) {
        return;
    }

    GlassWindowData &glass = it->second;
    GlassRenderData &render = glass.render[m_currentView];
    if (!shouldDraw(w, mask, data, coverage != nullptr)) {
        return;
    }

    // The shape follows the window's transform. A bent window: all of the area it can reach, cut
    // to the window itself by `coverage` in the shader.
    RegionF shape = coverage ? RegionF(RectF(RectF(coverageArea).scaled(1.0 / viewport.scale()).roundedOut())) : glassRegion(w);
    if (!coverage) {
        if (data.xScale() != 1 || data.yScale() != 1) {
            shape.scale(data.xScale(), data.yScale());
        }
        if (data.xTranslation() || data.yTranslation()) {
            shape.translate(data.xTranslation(), data.yTranslation());
        }
        shape.translate(w->pos());
    }

    const Rect backgroundRect = shape.boundingRect().rounded();
    const Rect scaledBackgroundRect = backgroundRect.scaled(viewport.scale()).rounded();
    const Rect deviceBackgroundRect = viewport.mapToDeviceCoordinates(backgroundRect).rounded();
    // The coverage texture already holds the window's own opacity.
    const float opacity = coverage ? data.opacity() : w->opacity() * data.opacity();

    // The part that will actually be drawn; all of it may be clipped away.
    QList<RectF> effectiveShape;
    effectiveShape.reserve(shape.rects().size());
    if (deviceRegion != Region::infinite()) {
        for (const Rect &clipRect : deviceRegion.rects()) {
            const RectF deviceClipRect = clipRect.translated(-deviceBackgroundRect.topLeft());
            for (const RectF &shapeRect : shape.rects()) {
                const RectF deviceShapeRect = shapeRect.translated(-backgroundRect.topLeft()).scaled(viewport.scale()).rounded();
                if (const RectF intersected = deviceClipRect.intersected(deviceShapeRect); !intersected.isEmpty()) {
                    effectiveShape.append(intersected);
                }
            }
        }
    } else {
        for (const RectF &rect : shape.rects()) {
            effectiveShape.append(rect.translated(-backgroundRect.topLeft()).scaled(viewport.scale()).rounded());
        }
    }
    // Only a corner may need repainting: a rounded shape is drawn over its whole box (see below).
    if (effectiveShape.isEmpty() && (deviceRegion == Region::infinite() || (deviceRegion & deviceBackgroundRect).isEmpty())) {
        return;
    }

    // Offscreen targets: the first holds the unblurred background.
    GLenum textureFormat = GL_RGBA8;
    if (renderTarget.texture()) {
        textureFormat = renderTarget.texture()->internalFormat();
    }
    const BlurLevel &blur = blurOf(glass);
    if (render.framebuffers.size() != (blur.iterations + 1) || render.textures[0]->size() != backgroundRect.size() || render.textures[0]->internalFormat() != textureFormat) {
        render.framebuffers.clear();
        render.textures.clear();

        glClearColor(0, 0, 0, 0);
        for (size_t i = 0; i <= blur.iterations; ++i) {
            auto texture = GLTexture::allocate(textureFormat, backgroundRect.size() / (1 << i));
            if (!texture) {
                qCWarning(AIRLY_GLASS) << "Failed to allocate an offscreen texture";
                return;
            }
            texture->setFilter(GL_LINEAR);
            texture->setWrapMode(GL_CLAMP_TO_EDGE);

            auto framebuffer = std::make_unique<GLFramebuffer>(texture.get());
            if (!framebuffer->valid()) {
                qCWarning(AIRLY_GLASS) << "Failed to create an offscreen framebuffer";
                return;
            }
            EglContext::currentContext()->pushFramebuffer(framebuffer.get());
            glClear(GL_COLOR_BUFFER_BIT);
            EglContext::currentContext()->popFramebuffer();
            render.textures.push_back(std::move(texture));
            render.framebuffers.push_back(std::move(framebuffer));
        }
    }

    // Copy only the pixels behind the shape that changed.
    const Region dirtyRegion = viewport.mapFromDeviceCoordinatesContained(deviceRegion) & backgroundRect;
    for (const Rect &dirtyRect : dirtyRegion.rects()) {
        render.framebuffers[0]->blitFromRenderTarget(renderTarget, viewport, dirtyRect, dirtyRect.translated(-backgroundRect.topLeft()));
    }

    // A region in separate pieces (no corner radius from the client) is drawn piece by piece, each
    // with its own shape, so every piece gets its own rim and edge. Otherwise one group: all of it.
    const float scale = viewport.scale();
    BorderRadius cornerRadius = w->window()->borderRadius();
    std::vector<ShapeInfo> pieces;
    std::vector<QList<RectF>> groups;
    if (cornerRadius.isNull() && !m_clearWindows.contains(w) && shape.rects().size() > 1) {
        std::vector<int> owner;
        const auto rects = shape.rects();
        pieces = piecesOf(QList<RectF>(rects.begin(), rects.end()), owner);
    }
    if (pieces.size() > 1) {
        groups.resize(pieces.size());
        for (const RectF &rect : std::as_const(effectiveShape)) {
            // The piece whose box holds the rect's centre (logical, like the boxes).
            const QPointF centre((rect.left() + rect.right()) / (2.0 * scale) + backgroundRect.x(),
                                 (rect.top() + rect.bottom()) / (2.0 * scale) + backgroundRect.y());
            size_t best = 0;
            double bestDistance = std::numeric_limits<double>::max();
            for (size_t p = 0; p < pieces.size(); ++p) {
                const RectF &pieceBox = pieces[p].box;
                const double dx = std::max({double(pieceBox.left()) - centre.x(), 0.0, centre.x() - double(pieceBox.right())});
                const double dy = std::max({double(pieceBox.top()) - centre.y(), 0.0, centre.y() - double(pieceBox.bottom())});
                const double distance = dx * dx + dy * dy;
                if (distance < bestDistance) {
                    bestDistance = distance;
                    best = p;
                }
            }
            groups[best].append(rect);
        }
    } else {
        pieces.clear();
        groups.push_back(effectiveShape);
    }

    // Each group is one shape: its box (centre and half size) and corner radii, device pixels.
    struct GroupShape {
        QVector4D box;
        QVector4D radius;
        bool edgeEffects = false;
        bool whole = false; ///< one rounded rectangle: drawn over its whole box, the shader cuts the corners
    };
    std::vector<GroupShape> groupShapes;
    if (coverage) {
        // One plain box over the whole area: no rounded edge to bend light along or light a rim on.
        const float halfWidth = scaledBackgroundRect.width() * 0.5f;
        const float halfHeight = scaledBackgroundRect.height() * 0.5f;
        groupShapes.push_back({QVector4D(halfWidth, halfHeight, halfWidth, halfHeight), QVector4D(), false, true});
    } else {
        const float settled = changed(w);
        if (m_clearWindows.contains(w) && (!w->isFullScreen() || settled < 1.0f)) {
            // The title bar paints its own top corners, so the window may report square ones there;
            // client-side decorated apps report none. The glass follows the window's rounding.
            // Like a Mac, windows keep their rounded corners when they fill the screen.
            const qreal r = std::max({cornerRadius.topLeft(), cornerRadius.topRight(), cornerRadius.bottomLeft(), cornerRadius.bottomRight()});
            const bool square = cornerRadius.isNull() && w->hasDecoration();
            // Going full screen the corners straighten as the window grows, and the other way round.
            const qreal share = settled >= 1.0f ? 1.0 : w->isFullScreen() ? 1.0 - settled : settled;
            cornerRadius = square ? BorderRadius() : BorderRadius((r > 0 ? r : 14.0) * share);
        }
        if (!cornerRadius.isNull()) {
            // The client told us its corner radius; the shape is the (transformed) window.
            const RectF transformedRect{
                w->frameGeometry().x() + data.xTranslation(),
                w->frameGeometry().y() + data.yTranslation(),
                w->frameGeometry().width() * data.xScale(),
                w->frameGeometry().height() * data.yScale(),
            };
            // Glass over all of the window (not just a part the app asked for) is drawn whole.
            const ShapeInfo info = shapeOf(w, shape);
            const bool whole = info.simple
                && std::abs(info.box.left() - transformedRect.left()) < 2 && std::abs(info.box.top() - transformedRect.top()) < 2
                && std::abs(info.box.right() - transformedRect.right()) < 2 && std::abs(info.box.bottom() - transformedRect.bottom()) < 2;
            const RectF nativeBox = transformedRect.scaled(scale).rounded().translated(-scaledBackgroundRect.topLeft());
            groupShapes.push_back({QVector4D(nativeBox.horizontalCenter(), nativeBox.verticalCenter(), nativeBox.width() * 0.5, nativeBox.height() * 0.5),
                                   cornerRadius.scaled(scale * std::min(data.xScale(), data.yScale())).rounded().toVector(),
                                   glass.material,
                                   whole});
        } else {
            const std::vector<ShapeInfo> infos = pieces.empty() ? std::vector<ShapeInfo>{shapeOf(w, shape)} : pieces;
            for (const ShapeInfo &info : infos) {
                // Edges on whole device pixels: a straight edge that falls between two pixels looks soft.
                const RectF nativeBox = info.box.scaled(scale).rounded().translated(-scaledBackgroundRect.topLeft());
                const float r = std::round(info.radius * scale);
                groupShapes.push_back({QVector4D(nativeBox.horizontalCenter(), nativeBox.verticalCenter(), nativeBox.width() * 0.5, nativeBox.height() * 0.5),
                                       QVector4D(r, r, r, r),
                                       glass.material && info.simple,
                                       info.simple});
            }
        }
    }

    // A region can only describe a rounded corner as a staircase of whole pixels. Drawn as it is,
    // the smooth edge the shader works out would be cut back to those steps, so a rounded
    // rectangle is drawn over its whole box (clipped to what is repainted) and the shader cuts
    // the corners, anti-aliased.
    for (size_t g = 0; g < groups.size() && g < groupShapes.size(); ++g) {
        const GroupShape &groupShape = groupShapes[g];
        if (!groupShape.whole) {
            continue;
        }
        const RectF area(0, 0, scaledBackgroundRect.width(), scaledBackgroundRect.height());
        const RectF box = RectF(groupShape.box.x() - groupShape.box.z(), groupShape.box.y() - groupShape.box.w(),
                                2 * groupShape.box.z(), 2 * groupShape.box.w())
                              .intersected(area);
        if (box.isEmpty()) {
            continue;
        }
        QList<RectF> rects;
        if (deviceRegion != Region::infinite()) {
            for (const Rect &clipRect : deviceRegion.rects()) {
                const RectF deviceClipRect = clipRect.translated(-deviceBackgroundRect.topLeft());
                if (const RectF intersected = deviceClipRect.intersected(box); !intersected.isEmpty()) {
                    rects.append(intersected);
                }
            }
        } else {
            rects.append(box);
        }
        groups[g] = rects;
    }

    // Geometry: 6 vertices for the offscreen passes, then the on-screen shape, group by group.
    GLVertexBuffer *vbo = GLVertexBuffer::streamingBuffer();
    vbo->reset();
    vbo->setAttribLayout(std::span(GLVertexBuffer::GLVertex2DLayout), sizeof(GLVertex2D));

    int vertexCount = 0;
    for (const QList<RectF> &group : std::as_const(groups)) {
        vertexCount += group.size() * 6;
    }
    if (vertexCount == 0) {
        return;
    }
    if (auto result = vbo->map<GLVertex2D>(6 + vertexCount)) {
        auto map = *result;
        size_t index = 0;
        appendQuad(map, index, RectF(0, 0, backgroundRect.width(), backgroundRect.height()), backgroundRect.width(), backgroundRect.height());
        for (const QList<RectF> &group : std::as_const(groups)) {
            for (const RectF &rect : group) {
                appendQuad(map, index, rect, scaledBackgroundRect.width(), scaledBackgroundRect.height());
            }
        }
        vbo->unmap();
    } else {
        qCWarning(AIRLY_GLASS) << "Failed to map the vertex buffer";
        return;
    }

    vbo->bindArrays();

    // Only what is about to be drawn has to be blurred, and what the blur reaches around it: a
    // blinking cursor doesn't blur its whole window again. Worked out from the screen backwards,
    // each pass covering all that the next one reads. In pixels of the first framebuffer.
    std::vector<QRectF> upsampled(render.framebuffers.size());
    std::vector<QRectF> downsampled(render.framebuffers.size());
    {
        QRectF drawn;
        for (const QList<RectF> &group : std::as_const(groups)) {
            for (const RectF &rect : group) {
                drawn |= QRectF(rect.x(), rect.y(), rect.width(), rect.height());
            }
        }
        drawn = QRectF(drawn.x() / scale, drawn.y() / scale, drawn.width() / scale, drawn.height() / scale);
        const auto grown = [&render](const QRectF &area, size_t level, float pixels) {
            // `pixels` of framebuffer `level`, and one and a half for the filtering in between.
            const QSizeF ratio(double(render.textures[0]->width()) / render.textures[level]->width(),
                               double(render.textures[0]->height()) / render.textures[level]->height());
            const double dx = (pixels + 1.5) * ratio.width();
            const double dy = (pixels + 1.5) * ratio.height();
            return area.adjusted(-dx, -dy, dx, dy);
        };
        // The curved edge looks up to this far inwards (22 px wide at most, see below).
        constexpr double Bend = 26;
        const size_t last = render.framebuffers.size() - 1;
        upsampled[1] = grown(drawn.adjusted(-Bend, -Bend, Bend, Bend), 1, blur.offset);
        for (size_t i = 2; i <= last; ++i) {
            upsampled[i] = grown(upsampled[i - 1], i, blur.offset);
        }
        downsampled[last] = upsampled[last];
        for (size_t i = last; i > 1; --i) {
            downsampled[i - 1] = grown(downsampled[i], i - 1, blur.offset * 0.5f);
        }
    }
    const auto limitTo = [&render](const QRectF &area, size_t level) {
        const QSize size = render.textures[level]->size();
        const double sx = double(size.width()) / render.textures[0]->width();
        const double sy = double(size.height()) / render.textures[0]->height();
        const int left = std::clamp(int(std::floor(area.left() * sx)), 0, size.width());
        const int right = std::clamp(int(std::ceil(area.right() * sx)), left, size.width());
        const int top = std::clamp(int(std::floor(area.top() * sy)), 0, size.height());
        const int bottom = std::clamp(int(std::ceil(area.bottom() * sy)), top, size.height());
        glScissor(left, size.height() - bottom, right - left, bottom - top); // rows run bottom-up
    };
    glEnable(GL_SCISSOR_TEST);

    // Dual Kawase: down-sample 50% per iteration...
    {
        ShaderManager::instance()->pushShader(m_downsamplePass.shader.get());

        QMatrix4x4 projection;
        projection.ortho(QRectF(0.0, 0.0, backgroundRect.width(), backgroundRect.height()));
        m_downsamplePass.shader->setUniform(m_downsamplePass.mvpMatrixLocation, projection);
        m_downsamplePass.shader->setUniform(m_downsamplePass.offsetLocation, blur.offset);

        for (size_t i = 1; i < render.framebuffers.size(); ++i) {
            const auto &read = render.framebuffers[i - 1];
            const auto &draw = render.framebuffers[i];
            const QVector2D halfpixel(0.5 / read->colorAttachment()->width(), 0.5 / read->colorAttachment()->height());
            m_downsamplePass.shader->setUniform(m_downsamplePass.halfpixelLocation, halfpixel);
            read->colorAttachment()->bind();
            GLFramebuffer::pushFramebuffer(draw.get());
            limitTo(downsampled[i], i);
            vbo->draw(GL_TRIANGLES, 0, 6);
        }

        ShaderManager::instance()->popShader();
    }

    // ...then up-sample 200% per iteration, except the last step, which the glass pass does on screen.
    {
        ShaderManager::instance()->pushShader(m_upsamplePass.shader.get());

        QMatrix4x4 projection;
        projection.ortho(QRectF(0.0, 0.0, backgroundRect.width(), backgroundRect.height()));
        m_upsamplePass.shader->setUniform(m_upsamplePass.mvpMatrixLocation, projection);
        m_upsamplePass.shader->setUniform(m_upsamplePass.offsetLocation, blur.offset);

        for (size_t i = render.framebuffers.size() - 1; i > 1; --i) {
            GLFramebuffer::popFramebuffer();
            const auto &read = render.framebuffers[i];
            const QVector2D halfpixel(0.5 / read->colorAttachment()->width(), 0.5 / read->colorAttachment()->height());
            m_upsamplePass.shader->setUniform(m_upsamplePass.halfpixelLocation, halfpixel);
            read->colorAttachment()->bind();
            limitTo(upsampled[i - 1], i - 1);
            vbo->draw(GL_TRIANGLES, 0, 6);
        }

        ShaderManager::instance()->popShader();
    }
    glDisable(GL_SCISSOR_TEST);

    // The glass pass: final up-sample, shape, saturation, refraction, colour split and grain.
    const bool full = effectiveLevel() == Level::Full;
    {
        ShaderManager::instance()->pushShader(m_glassPass.shader.get());

        QMatrix4x4 projection = viewport.projectionMatrix();
        projection.translate(scaledBackgroundRect.x(), scaledBackgroundRect.y());

        GLFramebuffer::popFramebuffer();
        const auto &read = render.framebuffers[1];
        const QVector2D halfpixel(0.5 / read->colorAttachment()->width(), 0.5 / read->colorAttachment()->height());

        m_glassPass.shader->setUniform(m_glassPass.mvpMatrixLocation, projection);
        m_glassPass.shader->setUniform(m_glassPass.colorMatrixLocation, m_colorMatrix);
        m_glassPass.shader->setUniform(m_glassPass.halfpixelLocation, halfpixel);
        m_glassPass.shader->setUniform(m_glassPass.offsetLocation, blur.offset);
        m_glassPass.shader->setUniform(m_glassPass.opacityLocation, opacity * opacity);
        m_glassPass.shader->setUniform(m_glassPass.grainLocation, m_grain);
        m_glassPass.shader->setUniform(m_glassPass.texSizeLocation, QVector2D(scaledBackgroundRect.width(), scaledBackgroundRect.height()));

        // Liquid glass is clear: the background as it is (the first framebuffer, before the
        // blur) shows through, on texture unit 1, mostly instead of the blurred one.
        const bool clear = glass.liquid && full && m_liquidClarity > 0.0f;
        if (clear) {
            glActiveTexture(GL_TEXTURE1);
            render.framebuffers[0]->colorAttachment()->bind();
            glActiveTexture(GL_TEXTURE0);
        }
        m_glassPass.shader->setUniform(m_glassPass.sharpLocation, 1);
        m_glassPass.shader->setUniform(m_glassPass.clarityLocation, clear ? m_liquidClarity : 0.0f);

        // The genie's bent window, on texture unit 2: the glass only where the window is.
        if (coverage) {
            glActiveTexture(GL_TEXTURE2);
            coverage->bind();
            glActiveTexture(GL_TEXTURE0);
        }
        m_glassPass.shader->setUniform(m_glassPass.coverageLocation, 2);
        m_glassPass.shader->setUniform(m_glassPass.coveredLocation, coverage ? 1.0f : 0.0f);
        if (coverage) {
            // Both pictures run bottom-up, and the window's may start between two of the glass's pixels.
            const RectF glassArea(scaledBackgroundRect);
            const RectF windowArea(coverageArea);
            const float sx = glassArea.width() / windowArea.width();
            const float sy = glassArea.height() / windowArea.height();
            m_glassPass.shader->setUniform(m_glassPass.coverageMapLocation,
                                           QVector4D(sx, sy, (glassArea.x() - windowArea.x()) / windowArea.width(),
                                                     1.0f - (glassArea.bottom() - windowArea.y()) / windowArea.height()));
            // Above the faint shadow around it. The Terminal draws its background half see-through.
            m_glassPass.shader->setUniform(m_glassPass.coverageEdgeLocation,
                                           isTerminal(w) ? QVector2D(TerminalBase - 0.09f, TerminalBase - 0.01f) : QVector2D(0.45f, 0.9f));
        }

        read->colorAttachment()->bind();

        glEnable(GL_BLEND);
        glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
        int first = 6;
        for (size_t g = 0; g < groups.size() && g < groupShapes.size(); ++g) {
            const GroupShape &groupShape = groupShapes[g];
            const int count = groups[g].size() * 6;
            if (count == 0) {
                continue;
            }
            // Small glass (the dock, buttons, pills) bends light along a deep edge, like a thick lens.
            // Large glass (menus, notifications, panels) only along a thin lip, so what is written on
            // it, and what shows through, stays sharp.
            // Liquid glass is a thicker lens: a deeper edge that pulls the image further in.
            const float shortSide = 2.0f * std::min(groupShape.box.z(), groupShape.box.w());
            const float maxEdge = (shortSide < 120.0f * scale ? (glass.liquid ? 22.0f : 18.0f) : (glass.liquid ? 14.0f : 10.0f)) * scale;
            const float edgeWidth = groupShape.edgeEffects && full ? std::clamp(shortSide * 0.26f, 6.0f * scale, maxEdge) : 0.0f;
            m_glassPass.shader->setUniform(m_glassPass.boxLocation, groupShape.box);
            m_glassPass.shader->setUniform(m_glassPass.radiusLocation, groupShape.radius);
            m_glassPass.shader->setUniform(m_glassPass.edgeWidthLocation, edgeWidth);
            // Clear glass bends the image more at its edge and splits its colours more, which
            // is all that shows where it is.
            m_glassPass.shader->setUniform(m_glassPass.refractionLocation, edgeWidth > 0 ? (glass.liquid ? 0.9f : 0.55f) : 0.0f);
            m_glassPass.shader->setUniform(m_glassPass.dispersionLocation, edgeWidth > 0 ? (glass.liquid ? 0.18f : 0.10f) : 0.0f);
            vbo->draw(GL_TRIANGLES, first, count);
            first += count;
        }
        glDisable(GL_BLEND);
        if (clear) {
            glActiveTexture(GL_TEXTURE1);
            glBindTexture(GL_TEXTURE_2D, 0);
            glActiveTexture(GL_TEXTURE0);
        }
        if (coverage) {
            glActiveTexture(GL_TEXTURE2);
            glBindTexture(GL_TEXTURE_2D, 0);
            glActiveTexture(GL_TEXTURE0);
        }

        ShaderManager::instance()->popShader();
    }

    vbo->unbindArrays();

    if (m_rimStrength > 0) {
        for (size_t g = 0; g < groups.size() && g < groupShapes.size(); ++g) {
            if (!groupShapes[g].edgeEffects || groups[g].isEmpty()) {
                continue;
            }
            RimJob job;
            job.draw = true;
            job.shape = groups[g];
            job.scaledBackgroundRect = scaledBackgroundRect;
            job.box = groupShapes[g].box;
            job.radius = groupShapes[g].radius;
            job.scale = scale;
            job.opacity = opacity;
            // Liquid glass catches the light brightly along its edge; frosted glass only shows a fine line.
            job.rim = m_rimStrength * (glass.liquid ? 1.25f : 0.85f);
            job.glow = glass.liquid ? 1.0f : 0.35f;
            s_rimJobs.push_back(std::move(job));
        }
    }
}

void GlassEffect::drawRim(const RenderViewport &viewport, EffectWindow *w, const WindowPaintData &data)
{
    Q_UNUSED(w)
    Q_UNUSED(data)
    for (const RimJob &job : s_rimJobs) {
        GLVertexBuffer *vbo = GLVertexBuffer::streamingBuffer();
        vbo->reset();
        vbo->setAttribLayout(std::span(GLVertexBuffer::GLVertex2DLayout), sizeof(GLVertex2D));
        const int vertexCount = job.shape.size() * 6;
        if (auto result = vbo->map<GLVertex2D>(vertexCount)) {
            auto map = *result;
            size_t index = 0;
            for (const RectF &rect : job.shape) {
                appendQuad(map, index, rect, job.scaledBackgroundRect.width(), job.scaledBackgroundRect.height());
            }
            vbo->unmap();
        } else {
            return;
        }
        vbo->bindArrays();

        ShaderManager::instance()->pushShader(m_rimPass.shader.get());
        QMatrix4x4 projection = viewport.projectionMatrix();
        projection.translate(job.scaledBackgroundRect.x(), job.scaledBackgroundRect.y());
        m_rimPass.shader->setUniform(m_rimPass.mvpMatrixLocation, projection);
        m_rimPass.shader->setUniform(m_rimPass.boxLocation, job.box);
        m_rimPass.shader->setUniform(m_rimPass.radiusLocation, job.radius);
        m_rimPass.shader->setUniform(m_rimPass.opacityLocation, job.opacity);
        m_rimPass.shader->setUniform(m_rimPass.rimLocation, job.rim);
        m_rimPass.shader->setUniform(m_rimPass.glowLocation, job.glow);
        m_rimPass.shader->setUniform(m_rimPass.scaleLocation, job.scale);
        m_rimPass.shader->setUniform(m_rimPass.outlineLocation, m_dark ? 0.42f : 0.15f);

        glEnable(GL_BLEND);
        glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
        vbo->draw(GL_TRIANGLES, 0, vertexCount);
        glDisable(GL_BLEND);

        ShaderManager::instance()->popShader();
        vbo->unbindArrays();
    }
}

// The genie bends the window on its way into or out of the dock, so there is no rounded
// rectangle for the glass to follow. The bent window is drawn into a texture first; the glass goes
// behind every pixel of it, and the window over that (see-through with Liquid Clear), all the way.
QRectF GlassEffect::wobbleReach(const EffectWindow *w)
{
    constexpr int WobbleReachRole = 0x41490001; // the same number as in components/wobble
    return w->data(WobbleReachRole).toRectF();
}

bool GlassEffect::drawBent(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, int mask, const Region &deviceRegion, WindowPaintData &data)
{
    // Where the bent window can be. The wobble says so; the genie is between the window and its
    // dock icon. Without an icon the genie heads for a panel: anywhere on this screen then.
    const double scale = viewport.scale();
    const Rect screen = viewport.scaledRenderRect();
    RectF reach = wobbleReach(w);
    if (m_genie.contains(w)) {
        const RectF icon = w->iconGeometry();
        reach = icon.isEmpty() ? viewport.renderRect() : w->expandedGeometry().united(icon);
    }
    const Rect needed = reach.scaled(scale).roundedOut().intersected(screen);
    auto it = m_windows.find(w);
    if (needed.isEmpty() || it == m_windows.end()) {
        return effects->drawWindow(renderTarget, viewport, w, mask, deviceRegion, data);
    }

    // On whole device pixels at any scale, so the window stays sharp; and in steps, so the
    // textures aren't made anew for every frame of a window that keeps changing its shape.
    const auto stepped = [](int length, int limit) {
        return std::min((length + 127) / 128 * 128, limit);
    };
    const QSize size(stepped(needed.width(), screen.width()), stepped(needed.height(), screen.height()));
    const Rect scaledArea(QPoint(std::clamp(needed.x(), screen.x(), screen.x() + screen.width() - size.width()),
                                 std::clamp(needed.y(), screen.y(), screen.y() + screen.height() - size.height())),
                          size);
    const RectF area = RectF(scaledArea).scaled(1.0 / scale);
    GlassRenderData &render = it->second.render[m_currentView];
    if (!render.genieTexture || render.genieTexture->size() != scaledArea.size()) {
        render.genieFramebuffer.reset();
        render.genieTexture = GLTexture::allocate(GL_RGBA8, scaledArea.size());
        if (render.genieTexture) {
            render.genieTexture->setFilter(GL_LINEAR);
            render.genieTexture->setWrapMode(GL_CLAMP_TO_EDGE);
            render.genieFramebuffer = std::make_unique<GLFramebuffer>(render.genieTexture.get());
        }
        if (!render.genieFramebuffer || !render.genieFramebuffer->valid()) {
            qCWarning(AIRLY_GLASS) << "Failed to create the bent window's framebuffer";
            render.genieFramebuffer.reset();
            render.genieTexture.reset();
            return effects->drawWindow(renderTarget, viewport, w, mask, deviceRegion, data);
        }
    }

    // The rest of the chain (the genie, the wobble) draws the bent window into the texture, in
    // sRGB like KWin's own offscreen windows, and solid: see-through while it is dragged comes on top.
    bool painted;
    GLFramebuffer::pushFramebuffer(render.genieFramebuffer.get());
    glClearColor(0, 0, 0, 0);
    glClear(GL_COLOR_BUFFER_BIT);
    {
        RenderTarget target(render.genieFramebuffer.get());
        RenderViewport bentViewport(area, scale, target, QPoint());
        WindowPaintData bentData = data;
        bentData.setOpacity(1.0);
        bentData.setCrossFadeProgress(1.0);
        painted = effects->drawWindow(target, bentViewport, w, mask, Region::infinite(), bentData);
    }
    GLFramebuffer::popFramebuffer();
    if (!painted) {
        return false;
    }

    drawGlass(renderTarget, viewport, w, mask, deviceRegion, data, render.genieTexture.get(), scaledArea);

    // The window over its glass.
    const bool clear = m_clearWindows.contains(w) && m_clearPass.shader;
    GLShader *shader = clear ? m_clearPass.shader.get()
                             : ShaderManager::instance()->shader(ShaderTrait::MapTexture | ShaderTrait::Modulate | ShaderTrait::AdjustSaturation | ShaderTrait::TransformColorspace);
    ShaderBinder binder(shader);
    if (clear) {
        setClearUniforms(shader, w);
    }

    GLVertexBuffer *vbo = GLVertexBuffer::streamingBuffer();
    vbo->reset();
    vbo->setAttribLayout(std::span(GLVertexBuffer::GLVertex2DLayout), sizeof(GLVertex2D));
    if (auto result = vbo->map<GLVertex2D>(6)) {
        auto map = *result;
        size_t index = 0;
        appendQuad(map, index, RectF(0, 0, scaledArea.width(), scaledArea.height()), scaledArea.width(), scaledArea.height());
        vbo->unmap();
    } else {
        return true;
    }
    vbo->bindArrays();

    QMatrix4x4 mvp = viewport.projectionMatrix();
    mvp.translate(scaledArea.x(), scaledArea.y());
    const auto toXYZ = renderTarget.colorDescription()->containerColorimetry().toXYZ();
    shader->setUniform(GLShader::Mat4Uniform::ModelViewProjectionMatrix, mvp);
    const float solid = data.opacity();
    shader->setUniform(GLShader::Vec4Uniform::ModulationConstant, QVector4D(solid, solid, solid, solid)); // the rest is in the texture
    shader->setUniform(GLShader::FloatUniform::Saturation, 1.0f);
    shader->setUniform(GLShader::Vec3Uniform::PrimaryBrightness, QVector3D(toXYZ(1, 0), toXYZ(1, 1), toXYZ(1, 2)));
    shader->setUniform(GLShader::IntUniform::TextureWidth, scaledArea.width());
    shader->setUniform(GLShader::IntUniform::TextureHeight, scaledArea.height());
    shader->setColorspaceUniforms(ColorDescription::sRGB, renderTarget.colorDescription(), RenderingIntent::Perceptual);

    const bool clipping = deviceRegion != Region::infinite();
    const Region clipRegion = clipping ? viewport.transform().map(deviceRegion, renderTarget.transformedSize()) : Region::infinite();
    if (clipping) {
        glEnable(GL_SCISSOR_TEST);
    }
    glEnable(GL_BLEND);
    glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
    render.genieTexture->bind();
    vbo->draw(clipRegion, GL_TRIANGLES, 0, 6, clipping);
    render.genieTexture->unbind();
    glDisable(GL_BLEND);
    if (clipping) {
        glDisable(GL_SCISSOR_TEST);
    }
    vbo->unbindArrays();

    if (m_genie.contains(w)) {
        m_genieGlass.insert(w);
    }
    return true;
}

float GlassEffect::changed(const EffectWindow *w) const
{
    const auto it = m_clearWindows.find(w);
    if (it == m_clearWindows.end() || !it->second.changing || !it->second.before.texture || m_changeDuration.count() <= 0) {
        return 1.0f;
    }
    const float t = std::clamp(std::chrono::duration<float>(std::chrono::steady_clock::now() - *it->second.changing)
                                   / std::chrono::duration<float>(m_changeDuration),
                               0.0f, 1.0f);
    return 1.0f - (1.0f - t) * (1.0f - t) * (1.0f - t); // OutCubic, like the window's growing
}

void GlassEffect::sizeChanged(EffectWindow *w, const RectF &before)
{
    const auto it = m_clearWindows.find(w);
    if (it == m_clearWindows.end() || w->isUserResize() || !it->second.now.texture || it->second.now.frame != before.size()) {
        return;
    }
    // KWin's own fade for full screen takes its picture now, when the app has already drawn itself
    // at its new size: the new layout, squeezed into the old window. This one is from before.
    // It is let go before the next frame unless the window's state changes too (stateChanged).
    ClearWindow &clear = it->second;
    effects->makeOpenGLContextCurrent();
    clear.before = std::move(clear.now);
    clear.now = {};
    clear.changing.reset();
}

void GlassEffect::stateChanged(EffectWindow *w)
{
    if (const auto it = m_clearWindows.find(w); it != m_clearWindows.end() && it->second.before.texture && !it->second.changing) {
        it->second.changing = std::chrono::steady_clock::now();
        effects->addRepaintFull();
    }
}

bool GlassEffect::refresh(EffectWindow *w, ClearWindow &clear)
{
    const double scale = w->screen()->scale();
    const RectF whole = snapToPixels(w->expandedGeometry(), scale);
    const QSize size = (whole.size() * scale).toSize();
    if (size.isEmpty()) {
        return false;
    }
    Picture &picture = clear.now;
    if (!picture.texture || picture.texture->size() != size) {
        picture.framebuffer.reset();
        picture.texture = GLTexture::allocate(GL_RGBA8, size);
        if (picture.texture) {
            picture.texture->setFilter(GL_LINEAR);
            picture.texture->setWrapMode(GL_CLAMP_TO_EDGE);
            picture.framebuffer = std::make_unique<GLFramebuffer>(picture.texture.get());
        }
        if (!picture.framebuffer || !picture.framebuffer->valid()) {
            qCWarning(AIRLY_GLASS) << "Failed to create a window's framebuffer";
            picture = {};
            return false;
        }
        picture.dirty = true;
    }
    picture.area = whole.translated(-snapToPixels(w->frameGeometry(), scale).topLeft());
    picture.frame = w->frameGeometry().size();
    if (!picture.dirty) {
        return true;
    }

    RenderTarget target(picture.framebuffer.get());
    RenderViewport viewport(whole, scale, target, QPoint());
    GLFramebuffer::pushFramebuffer(picture.framebuffer.get());
    glClearColor(0, 0, 0, 0);
    glClear(GL_COLOR_BUFFER_BIT);
    WindowPaintData data;
    // KWin's animations fade the window's old layout over the new one, right into this picture,
    // which then kept the old layout, stretched, until the app next drew something. Only the window
    // as it is now belongs here; drawClear does the fade.
    data.setCrossFadeProgress(1.0);
    const bool painted = effects->drawWindow(target, viewport, w, PAINT_WINDOW_TRANSFORMED | PAINT_WINDOW_TRANSLUCENT, Region::infinite(), data);
    GLFramebuffer::popFramebuffer();
    picture.dirty = !painted;
    return painted;
}

void GlassEffect::drawClear(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, const Region &deviceRegion, const WindowPaintData &data, ClearWindow &clear)
{
    const double scale = viewport.scale();
    const Picture &now = clear.now;
    const float share = 1.0f - changed(w);
    const QSizeF frame = w->frameGeometry().size();

    // The window as it was, stretched so that its frame fits the frame of now, its shadow around it.
    RectF area = now.area;
    RectF beforeArea;
    if (share > 0.0f) {
        const double sx = frame.width() / clear.before.frame.width();
        const double sy = frame.height() / clear.before.frame.height();
        const RectF &from = clear.before.area;
        beforeArea = RectF(from.x() * sx, from.y() * sy, from.width() * sx, from.height() * sy);
        area = area.united(beforeArea);
    }

    GLShader *shader = m_clearPass.shader.get();
    ShaderBinder binder(shader);
    setClearUniforms(shader, w);
    shader->setUniform(m_clearPass.beforeShareLocation, share);

    // Texture rows run bottom-up.
    const auto across = [](const RectF &picture, double x) {
        return float((x - picture.x()) / picture.width());
    };
    const auto up = [](const RectF &picture, double y) {
        return float(1.0 - (y - picture.y()) / picture.height());
    };
    if (share > 0.0f) {
        const float sx = now.area.width() / beforeArea.width();
        const float sy = now.area.height() / beforeArea.height();
        shader->setUniform(m_clearPass.beforeMapLocation,
                           QVector4D(sx, sy, across(beforeArea, now.area.x()), up(beforeArea, now.area.bottom())));
        glActiveTexture(GL_TEXTURE1);
        clear.before.texture->bind();
        glActiveTexture(GL_TEXTURE0);
    }

    GLVertexBuffer *vbo = GLVertexBuffer::streamingBuffer();
    vbo->reset();
    vbo->setAttribLayout(std::span(GLVertexBuffer::GLVertex2DLayout), sizeof(GLVertex2D));
    if (auto result = vbo->map<GLVertex2D>(6)) {
        auto map = *result;
        const auto vertex = [&](double x, double y) {
            return GLVertex2D{.position = QVector2D(std::round(x * scale), std::round(y * scale)),
                              .texcoord = QVector2D(across(now.area, x), up(now.area, y))};
        };
        map[0] = map[3] = vertex(area.left(), area.top());
        map[1] = map[5] = vertex(area.right(), area.bottom());
        map[2] = vertex(area.left(), area.bottom());
        map[4] = vertex(area.right(), area.top());
        vbo->unmap();
        vbo->bindArrays();

        QMatrix4x4 mvp = viewport.projectionMatrix();
        mvp.translate(std::round(w->x() * scale), std::round(w->y() * scale));
        const float rgb = data.brightness() * data.opacity();
        const auto toXYZ = renderTarget.colorDescription()->containerColorimetry().toXYZ();
        shader->setUniform(GLShader::Mat4Uniform::ModelViewProjectionMatrix, mvp * data.toMatrix(scale));
        shader->setUniform(GLShader::Vec4Uniform::ModulationConstant, QVector4D(rgb, rgb, rgb, data.opacity()));
        shader->setUniform(GLShader::FloatUniform::Saturation, data.saturation());
        shader->setUniform(GLShader::Vec3Uniform::PrimaryBrightness, QVector3D(toXYZ(1, 0), toXYZ(1, 1), toXYZ(1, 2)));
        shader->setUniform(GLShader::IntUniform::TextureWidth, now.texture->width());
        shader->setUniform(GLShader::IntUniform::TextureHeight, now.texture->height());
        shader->setColorspaceUniforms(ColorDescription::sRGB, renderTarget.colorDescription(), RenderingIntent::Perceptual);

        const bool clipping = deviceRegion != Region::infinite();
        const Region clipRegion = clipping ? viewport.transform().map(deviceRegion, renderTarget.transformedSize()) : Region::infinite();
        if (clipping) {
            glEnable(GL_SCISSOR_TEST);
        }
        glEnable(GL_BLEND);
        glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
        now.texture->bind();
        vbo->draw(clipRegion, GL_TRIANGLES, 0, 6, clipping);
        now.texture->unbind();
        glDisable(GL_BLEND);
        if (clipping) {
            glDisable(GL_SCISSOR_TEST);
        }
        vbo->unbindArrays();
    }
    if (share > 0.0f) {
        glActiveTexture(GL_TEXTURE1);
        clear.before.texture->unbind();
        glActiveTexture(GL_TEXTURE0);
    }
}

void GlassEffect::prePaintWindow(RenderView *view, EffectWindow *w, WindowPrePaintData &data)
{
    if (m_clearWindows.contains(w)) {
        // Windows below must be drawn, or there is nothing to see through to.
        data.setTranslucent();
    }
    effects->prePaintWindow(view, w, data);
}

bool GlassEffect::isTerminal(const EffectWindow *w)
{
    return w->windowClass().contains(QLatin1String("konsole"), Qt::CaseInsensitive);
}

void GlassEffect::setClearUniforms(GLShader *shader, EffectWindow *w)
{
    const float clear = clearness(w);
    shader->setUniform(m_clearPass.beforeLocation, 1); // texture unit 1
    shader->setUniform(m_clearPass.beforeShareLocation, 0.0f);
    shader->setUniform(m_clearPass.clarityLocation, m_clarity * 0.8f * clear);
    if (isTerminal(w)) {
        // Starts from how Konsole draws it (as the genie leaves it), towards the level set.
        shader->setUniform(m_clearPass.terminalBaseLocation, TerminalBase);
        shader->setUniform(m_clearPass.terminalTargetLocation, TerminalBase + (m_terminalOpacity - TerminalBase) * clear);
    } else {
        shader->setUniform(m_clearPass.terminalBaseLocation, 0.0f);
    }
}

bool GlassEffect::wantsClear(const EffectWindow *w) const
{
    if (!m_clearPass.shader) {
        return false;
    }
    // The Terminal always: its background's level is set here (Terminal > Transparency...), live.
    const bool terminal = isTerminal(w);
    if (!terminal && (m_clarity <= 0 || m_clearKeys.isEmpty())) {
        return false;
    }
    // Full-screen windows keep their glass, like a Mac's full-screen apps (the wallpaper shows
    // through, blurred); only the corners are square there.
    if (!(w->isNormalWindow() || w->isDialog() || w->isUtility()) || w->isDesktop()) {
        return false;
    }
    if (isNavigationLayer(w)) {
        return false; // already glass
    }
    // Shell surfaces (the notch, Launchpad, the Downloads stack, Control Centre) draw their own
    // glass where they want it. KWin calls one with a scope it doesn't know a normal window, and
    // Liquid Clear would fill all of it with glass: a pane across the top of the screen around the
    // notch, or the whole screen behind Control Centre.
    // (KWin doesn't export LayerShellV1Window, so it is found by its class name.)
    if (w->window()->inherits("KWin::LayerShellV1Window")) {
        return false;
    }
    if (terminal) {
        return true;
    }
    const QString windowClass = w->windowClass().toLower();
    for (const QString &excluded : m_clearExclude) {
        if (!excluded.isEmpty() && windowClass.contains(excluded.toLower())) {
            return false;
        }
    }
    if (w->isFullScreen()) {
        for (const QString &excluded : m_clearExcludeFullScreen) {
            if (!excluded.isEmpty() && windowClass.contains(excluded.toLower())) {
                return false;
            }
        }
    }
    return true;
}

void GlassEffect::updateClear(EffectWindow *w)
{
    const bool want = wantsClear(w);
    const bool has = m_clearWindows.contains(w);
    if (want && !has) {
        ClearWindow &clear = m_clearWindows[w];
        clear.effect = ItemEffect(w->windowItem());
        clear.damaged = connect(w, &EffectWindow::windowDamaged, this, [this](EffectWindow *window) {
            if (const auto it = m_clearWindows.find(window); it != m_clearWindows.end()) {
                it->second.now.dirty = true;
            }
        });
    } else if (!want && has) {
        const auto it = m_clearWindows.find(w);
        disconnect(it->second.damaged);
        effects->makeOpenGLContextCurrent();
        m_clearWindows.erase(it);
    }
    updateGlassRegion(w);
    if (want != has) {
        w->addRepaintFull();
    }
}

void GlassEffect::readClearColors()
{
    KSharedConfig::Ptr globals = KSharedConfig::openConfig(QStringLiteral("kdeglobals"));
    globals->reparseConfiguration();

    auto vec = [](const QColor &c) {
        return QVector3D(c.redF(), c.greenF(), c.blueF());
    };
    QList<ClearKey> keys;
    auto add = [&](const QColor &background, const QColor &ink, float weight) {
        if (!background.isValid() || !ink.isValid() || keys.size() >= MaxClearKeys) {
            return;
        }
        for (const ClearKey &key : std::as_const(keys)) {
            if (key.background == vec(background) && key.ink == vec(ink)) {
                return;
            }
        }
        keys.append({vec(background), vec(ink), weight});
    };
    // Window and header colours are the frame of an app (sidebars, toolbars, title bar): fully
    // clear. View colours are content (lists, documents): a little more solid, so text stays easy.
    const struct {
        const char *group;
        float weight;
    } sets[] = {{"Colors:Window", 1.0f}, {"Colors:Header", 1.0f}, {"Colors:View", 0.75f}};
    for (const auto &set : sets) {
        const KConfigGroup group(globals, QString::fromLatin1(set.group));
        const QColor background = group.readEntry("BackgroundNormal", QColor());
        add(background, group.readEntry("ForegroundNormal", QColor()), set.weight);
        add(background, group.readEntry("ForegroundInactive", QColor()), set.weight);
    }
    for (const auto &set : sets) {
        const KConfigGroup group(globals, QString::fromLatin1(set.group));
        add(group.readEntry("BackgroundAlternate", QColor()), group.readEntry("ForegroundNormal", QColor()), set.weight);
    }
    m_clearKeys = keys;

    const QColor window = KConfigGroup(globals, QStringLiteral("Colors:Window")).readEntry("BackgroundNormal", QColor(239, 240, 241));
    m_dark = qGray(window.rgb()) < 128;
}

void GlassEffect::clearColorsChanged()
{
    const QList<ClearKey> before = m_clearKeys;
    readClearColors();
    if (m_clearKeys.size() == before.size()
        && std::equal(m_clearKeys.cbegin(), m_clearKeys.cend(), before.cbegin(), [](const ClearKey &a, const ClearKey &b) {
               return a.background == b.background && a.ink == b.ink && a.weight == b.weight;
           })) {
        return;
    }
    uploadClearUniforms();
    const auto stackingOrder = effects->stackingOrder();
    for (EffectWindow *window : stackingOrder) {
        updateClear(window);
    }
    effects->addRepaintFull();
}

void GlassEffect::uploadClearUniforms()
{
    if (!m_clearPass.shader) {
        return;
    }
    if (!EglContext::currentContext()) {
        (void)effects->openglContext()->makeCurrent();
    }
    ShaderBinder binder(m_clearPass.shader.get());
    GLShader *shader = m_clearPass.shader.get();
    const int count = std::min<int>(m_clearKeys.size(), MaxClearKeys);
    shader->setUniform(m_clearPass.keyCountLocation, count);
    // At the clear end, a fifth of the background colour stays, so windows never vanish.
    shader->setUniform(m_clearPass.clarityLocation, m_clarity * 0.8f);
    for (int i = 0; i < count; ++i) {
        shader->setUniform(m_clearPass.keyLocations[i], m_clearKeys[i].background);
        shader->setUniform(m_clearPass.inkLocations[i], m_clearKeys[i].ink);
        shader->setUniform(m_clearPass.weightLocations[i], m_clearKeys[i].weight);
    }
}

void GlassEffect::collectTimings()
{
    using namespace std::chrono;
    // Results from three frames ago are ready, so reading them never waits for the GPU.
    while (!m_pendingQueries.empty() && m_pendingQueries.front().frame + 3 <= m_frame) {
        PendingQuery pending = std::move(m_pendingQueries.front());
        m_pendingQueries.pop_front();
        const auto span = pending.query->query();
        if (!span) {
            continue;
        }
        if (pending.frame != m_timingLastFrame) {
            if (m_timingFrameSum.count() > 0) {
                m_timingSum += m_timingFrameSum;
                m_timingMax = std::max(m_timingMax, m_timingFrameSum);
                ++m_timingFrames;
            }
            m_timingFrameSum = nanoseconds::zero();
            m_timingLastFrame = pending.frame;
        }
        m_timingFrameSum += duration_cast<nanoseconds>(span->end - span->start);
    }

    const auto now = steady_clock::now();
    if (now - m_timingReported >= seconds(2) && m_timingFrames > 0) {
        const double average = duration<double, std::milli>(m_timingSum).count() / m_timingFrames;
        const double maximum = duration<double, std::milli>(m_timingMax).count();
        qCInfo(AIRLY_GLASS, "GPU time: %.3f ms per frame on average, %.3f ms at most (%llu frames, level %s%s)",
               average, maximum, static_cast<unsigned long long>(m_timingFrames),
               effectiveLevel() == Level::Full ? "Full" : "Subtle", m_powerSaver ? ", power saver" : "");
        m_timingSum = nanoseconds::zero();
        m_timingMax = nanoseconds::zero();
        m_timingFrames = 0;
        m_timingReported = now;
    }
}

bool GlassEffect::isActive() const
{
    return m_valid && !effects->isScreenLocked();
}

bool GlassEffect::blocksDirectScanout() const
{
    return false;
}

} // namespace Airly

#include "moc_glass.cpp"
