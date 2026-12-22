/*
    Airly Glass: the one glass material of Airly OS.

    Based on KWin's Blur effect (Plasma 6.8):
    SPDX-FileCopyrightText: 2010 Fredrik Höglund <fredrik@kde.org>
    SPDX-FileCopyrightText: 2018 Alex Nemeth <alex.nemeth329@gmail.com>
    SPDX-FileCopyrightText: 2026 Airly OS contributors

    SPDX-License-Identifier: GPL-3.0-or-later
*/

#pragma once

#include "effect/effect.h"
#include "effect/effectwindow.h"
#include "opengl/glutils.h"
#include "scene/item.h"

#include <KConfigWatcher>

#include <QList>
#include <QStringList>

#include <chrono>
#include <deque>
#include <memory>
#include <optional>
#include <unordered_map>
#include <unordered_set>

namespace KWin
{
class BackgroundEffectItem;
class GLRenderTimeQuery;
}

namespace Airly
{

using namespace KWin;

struct GlassRenderData
{
    /// Dual Kawase render targets; the first holds the unblurred background behind the window.
    std::vector<std::unique_ptr<GLTexture>> textures;
    std::vector<std::unique_ptr<GLFramebuffer>> framebuffers;
    /// The window as the genie or the wobble bends it, drawn first so the glass can go
    /// behind every pixel of it (see drawBent).
    std::unique_ptr<GLTexture> genieTexture;
    std::unique_ptr<GLFramebuffer> genieFramebuffer;
};

struct GlassWindowData
{
    std::optional<RegionF> content; ///< glass region behind the window contents
    std::optional<RegionF> frame; ///< glass region behind the decoration
    bool material = false; ///< part of the navigation layer: gets the full material (rim, refraction)
    bool liquid = false; ///< Liquid glass (see isLiquid): clearer, a deeper lens edge, a brighter rim
    std::unordered_map<RenderView *, GlassRenderData> render;
    std::unique_ptr<BackgroundEffectItem> item;
};

class GlassEffect : public Effect
{
    Q_OBJECT

public:
    enum class Level {
        Subtle = 1, ///< blur, tint and lit rim
        Full = 2, ///< adds edge refraction and a slight colour split
    };

    GlassEffect();
    ~GlassEffect() override;

    static bool supported();
    static bool enabledByDefault();

    void reconfigure(ReconfigureFlags flags) override;
    void prePaintScreen(ScreenPrePaintData &data) override;
    void postPaintScreen() override;
    void prePaintWindow(RenderView *view, EffectWindow *w, WindowPrePaintData &data) override;
    bool drawWindow(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, int mask, const Region &deviceRegion, WindowPaintData &data) override;

    bool provides(Feature feature) override;
    bool isActive() const override;
    bool blocksDirectScanout() const override;
    bool eventFilter(QObject *watched, QEvent *event) override;

    int requestedEffectChainPosition() const override
    {
        return 20; // same slot as KWin's blur, which Airly Glass replaces
    }

public Q_SLOTS:
    void slotWindowAdded(KWin::EffectWindow *w);
    void slotWindowDeleted(KWin::EffectWindow *w);
    void slotViewRemoved(KWin::RenderView *view);
#if KWIN_BUILD_X11
    void slotPropertyNotify(KWin::EffectWindow *w, long atom);
#endif
    void setupDecorationConnections(EffectWindow *w);

private Q_SLOTS:
    void powerProfileChanged(const QString &interface, const QVariantMap &changed, const QStringList &invalidated);
    void clearColorsChanged();

private:
    void initStrengthValues();
    void readPowerProfile();
    Level effectiveLevel() const;
    RegionF glassRegion(EffectWindow *w) const;
    RegionF decorationGlassRegion(const EffectWindow *w) const;
    bool decorationSupportsBlurBehind(const EffectWindow *w) const;
    float clearness(EffectWindow *w) const; ///< 0 solid .. 1 as clear as set, while turning clear
    /// `bent`: drawn through drawBent, which follows any shape, so a window bent out of shape is fine.
    bool shouldDraw(const EffectWindow *w, int mask, const WindowPaintData &data, bool bent = false) const;
    static bool isMenuBar(const EffectWindow *w);
    static bool isNavigationLayer(const EffectWindow *w);
    /// Two materials, like a Mac's. Liquid: glass you look through at what is behind (the dock,
    /// Control Centre, the volume and brightness pop-ups), only lightly blurred, bending light
    /// along a deep edge, with a bright lit rim. Frosted: glass that carries text to read (menus,
    /// popups, tooltips, notifications, the launcher, app windows), blurred more, so the words
    /// stay easy to read whatever is behind.
    static bool isLiquid(const EffectWindow *w);
    void updateGlassRegion(EffectWindow *w);
    /// With `coverage`, the glass fills `coverageArea` (logical) wherever that texture holds the
    /// window: a bent shape (the genie, the wobble), which no rounded rectangle describes.
    void drawGlass(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, int mask, const Region &deviceRegion, WindowPaintData &data,
                   GLTexture *coverage = nullptr, const Rect &coverageArea = Rect());
    /// Where Airly's wobble has bent the window to (set by components/wobble), or nothing.
    static QRectF wobbleReach(const EffectWindow *w);
    static void releaseBent(GlassWindowData &glass);
    bool drawBent(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, int mask, const Region &deviceRegion, WindowPaintData &data);
    /// A window's picture, drawn once and kept until the window changes.
    struct Picture
    {
        std::unique_ptr<GLTexture> texture;
        std::unique_ptr<GLFramebuffer> framebuffer;
        RectF area; ///< what it shows, from the window's top-left corner, logical
        QSizeF frame; ///< the size of the window in it
        bool dirty = true;
    };
    struct ClearWindow
    {
        ItemEffect effect; ///< keeps the window composited
        Picture now;
        /// The window as it was before it went in or out of full screen (or filled the screen):
        /// fades into the new one while the window grows, so its layout never jumps.
        Picture before;
        std::optional<std::chrono::steady_clock::time_point> changing;
        QMetaObject::Connection damaged;
    };
    bool refresh(EffectWindow *w, ClearWindow &clear);
    void drawClear(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, const Region &deviceRegion, const WindowPaintData &data, ClearWindow &clear);
    float changed(const EffectWindow *w) const; ///< 0 just gone in or out of full screen .. 1 settled
    void sizeChanged(EffectWindow *w, const RectF &before);
    void stateChanged(EffectWindow *w);
    void drawRim(const RenderViewport &viewport, EffectWindow *w, const WindowPaintData &data);
    void collectTimings();

    // Liquid Clear: app windows show the glass through their own background colour.
    bool wantsClear(const EffectWindow *w) const;
    /// Apps that draw their own frameless, rounded window inside a see-through margin (Orbit's
    /// card, for one) get glass behind that card only, as a rounded rectangle, instead of behind
    /// the whole window (CardGlass in the settings).
    std::optional<RegionF> cardGlassRegion(const EffectWindow *w) const;
    static bool isTerminal(const EffectWindow *w);
    void setClearUniforms(GLShader *shader, EffectWindow *w); ///< the clarity and Terminal level for this window
    void updateClear(EffectWindow *w);
    void readClearColors();
    void uploadClearUniforms();

    struct ShapeInfo
    {
        RectF box; ///< logical, window-relative transform applied
        float radius = 0;
        bool simple = false; ///< the region is one rounded rectangle, so edge effects make sense
    };
    ShapeInfo shapeOf(EffectWindow *w, const RegionF &shape) const;
    static ShapeInfo shapeOfRects(const QList<RectF> &rects);
    /// A region that falls into separate pieces (say, Control Centre's tiles) gives one shape per
    /// piece, so each gets its own rim and edge; `owner` tells which piece each rect belongs to.
    std::vector<ShapeInfo> piecesOf(const QList<RectF> &rects, std::vector<int> &owner) const;

    struct
    {
        std::unique_ptr<GLShader> shader;
        int mvpMatrixLocation;
        int offsetLocation;
        int halfpixelLocation;
    } m_downsamplePass;

    struct
    {
        std::unique_ptr<GLShader> shader;
        int mvpMatrixLocation;
        int offsetLocation;
        int halfpixelLocation;
    } m_upsamplePass;

    struct
    {
        std::unique_ptr<GLShader> shader;
        int mvpMatrixLocation;
        int colorMatrixLocation;
        int offsetLocation;
        int halfpixelLocation;
        int boxLocation;
        int radiusLocation;
        int opacityLocation;
        int edgeWidthLocation;
        int refractionLocation;
        int dispersionLocation;
        int grainLocation;
        int texSizeLocation;
        int sharpLocation;
        int clarityLocation;
        int coverageLocation;
        int coveredLocation;
        int coverageMapLocation;
        int coverageEdgeLocation;
    } m_glassPass;

    struct
    {
        std::unique_ptr<GLShader> shader;
        int mvpMatrixLocation;
        int boxLocation;
        int radiusLocation;
        int opacityLocation;
        int rimLocation;
        int scaleLocation;
        int outlineLocation;
        int glowLocation;
    } m_rimPass;

    static constexpr int MaxClearKeys = 8;
    static constexpr std::chrono::milliseconds ClearFadeDuration{220};
    struct
    {
        std::unique_ptr<GLShader> shader;
        int keyCountLocation;
        int clarityLocation;
        int terminalBaseLocation;
        int terminalTargetLocation;
        int beforeLocation;
        int beforeMapLocation;
        int beforeShareLocation;
        int keyLocations[MaxClearKeys];
        int inkLocations[MaxClearKeys];
        int weightLocations[MaxClearKeys];
    } m_clearPass;

    struct ClearKey
    {
        QVector3D background; ///< a background colour of the colour scheme, 0..1
        QVector3D ink; ///< the text colour drawn on it, so letter edges can be told apart
        float weight; ///< how much of the clarity applies (content areas stay a little more solid)
    };
    QList<ClearKey> m_clearKeys;
    float m_clarity = 0; ///< 0 (solid windows) .. 1 (Liquid Clear)
    /// How solid the Terminal's background is drawn: picked in its app menu (TerminalOpacity),
    /// else in step with Liquid Clear. Konsole draws it TerminalBase solid (Airly's colour schemes).
    float m_terminalOpacity = 1;
    static constexpr float TerminalBase = 0.5f;
    bool m_dark = false; ///< the colour scheme is dark: the glass edges get a stronger dark outline
    bool m_menuBarBackground = false;
    QStringList m_clearExclude;
    QStringList m_clearExcludeFullScreen;
    struct CardGlass
    {
        QString windowClass; ///< lower case; matches a window whose class contains it
        float maxWidth = 0; ///< only while the window is at most this wide; 0: any width
        float side = 0; ///< from the left and right edges, logical pixels
        float topBottom = 0; ///< from the top and bottom edges
        float radius = 0; ///< the card's corner radius
    };
    QList<CardGlass> m_cardGlass;
    std::unordered_map<const EffectWindow *, ClearWindow> m_clearWindows;
    std::chrono::milliseconds m_changeDuration{250}; ///< as long as KWin's full-screen animation
    KConfigWatcher::Ptr m_colorWatcher;

    /// Windows the genie is pouring into or out of the dock, until when: they have no rectangle
    /// for the glass to follow, so drawBent draws them (glass behind the bent shape itself).
    std::unordered_map<EffectWindow *, std::chrono::steady_clock::time_point> m_genie;
    std::chrono::milliseconds m_genieDuration{400};
    /// Of those, the ones drawBent drew with their glass (and Liquid Clear) all the way.
    std::unordered_set<EffectWindow *> m_genieGlass;
    /// Liquid Clear windows back from the dock, since when: one drawn solid during the genie
    /// (no glass then) turns clear over a moment afterwards instead of all at once.
    std::unordered_map<EffectWindow *, std::chrono::steady_clock::time_point> m_clearFade;
    bool m_wobbly = false; ///< KWin's own Wobbly Windows is on: a window it bends gets no glass
    bool m_sliding = false; ///< the screen slides to another Space (KWin's Slide)
    bool m_painting = false; ///< between prePaintScreen and postPaintScreen

    bool m_valid = false;
#if KWIN_BUILD_X11
    long net_wm_blur_region = 0;
#endif
    RenderView *m_currentView = nullptr;

    // Settings
    Level m_level = Level::Full;
    bool m_followPowerSaver = true;
    bool m_powerSaver = false;
    bool m_timing = false;
    QMatrix4x4 m_colorMatrix;
    float m_rimStrength = 1.0;
    float m_liquidClarity = 0.8f; // share of the sharp background through Liquid glass
    float m_grain = 0.012;

    /// How much a material blurs: down-sampling iterations, the sampling offset, and how far
    /// repaints below it must reach.
    struct BlurLevel
    {
        size_t iterations = 3;
        float offset = 4.0;
        int expandSize = 50;
    };
    BlurLevel m_frosted;
    BlurLevel m_liquid{2, 3.0f, 20};
    const BlurLevel &blurOf(const GlassWindowData &data) const
    {
        return data.liquid ? m_liquid : m_frosted;
    }

    struct OffsetStruct
    {
        float minOffset;
        float maxOffset;
        int expandSize;
    };
    QList<OffsetStruct> m_offsets;

    struct StrengthStruct
    {
        int iteration;
        float offset;
    };
    QList<StrengthStruct> m_strengthValues;

    // GPU timing (debug): queries are read a few frames later so the GPU never stalls.
    struct PendingQuery
    {
        uint64_t frame;
        std::unique_ptr<GLRenderTimeQuery> query;
    };
    std::deque<PendingQuery> m_pendingQueries;
    uint64_t m_frame = 0;
    std::chrono::nanoseconds m_timingSum{0};
    std::chrono::nanoseconds m_timingMax{0};
    uint64_t m_timingFrames = 0;
    uint64_t m_timingLastFrame = 0;
    std::chrono::nanoseconds m_timingFrameSum{0};
    std::chrono::steady_clock::time_point m_timingReported;

    QMap<EffectWindow *, QMetaObject::Connection> m_regionConnections;
    std::unordered_map<EffectWindow *, GlassWindowData> m_windows;
};

inline bool GlassEffect::provides(Effect::Feature feature)
{
    if (feature == Blur) {
        return true;
    }
    return Effect::provides(feature);
}

} // namespace Airly
