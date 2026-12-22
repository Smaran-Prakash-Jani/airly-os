// Test only: saves every frame KWin draws, moves a pointer, and changes windows. Never shipped.
#include "core/inputdevice.h"
#include "core/output.h"
#include "core/rendertarget.h"
#include "core/renderviewport.h"
#include "effect/effect.h"
#include "effect/effecthandler.h"
#include "effect/effectwindow.h"
#include "input.h"
#include "opengl/glframebuffer.h"
#include "opengl/gltexture.h"
#include "window.h"
#include <QDBusConnection>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QImage>
#include <QTimer>
#include <epoxy/gl.h>
#include <linux/input-event-codes.h>

using namespace KWin;
using namespace Qt::StringLiterals;

class Pointer : public InputDevice
{
    Q_OBJECT
public:
    QString name() const override { return QStringLiteral("test pointer"); }
    bool isEnabled() const override { return true; }
    void setEnabled(bool) override {}
    bool isKeyboard() const override { return false; }
    bool isPointer() const override { return true; }
    bool isTouchpad() const override { return false; }
    bool isTouch() const override { return false; }
    bool isTabletTool() const override { return false; }
    bool isTabletPad() const override { return false; }
    bool isTabletModeSwitch() const override { return false; }
    bool isLidSwitch() const override { return false; }
};

class Recorder : public Effect
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.airlyos.Rec")
public:
    Recorder()
    {
        input()->addInputDevice(&m_pointer);
        QDBusConnection::sessionBus().registerObject(QStringLiteral("/Rec"), this, QDBusConnection::ExportAllSlots);
        m_clock.start();
    }
    ~Recorder() override { input()->removeInputDevice(&m_pointer); }
    int requestedEffectChainPosition() const override { return 0; }
    bool blocksDirectScanout() const override { return true; }
    bool isActive() const override { return m_on; }

    bool paintScreen(const RenderTarget &target, const RenderViewport &viewport, int mask, const Region &region, LogicalOutput *screen) override
    {
        const bool ok = effects->paintScreen(target, viewport, mask, region, screen);
        m_scale = viewport.scale();
        if (ok && !m_shot.isEmpty()) {
            // every device pixel, to judge how sharp it is
            const Rect all = viewport.renderRect().rounded();
            const QSize size = (viewport.renderRect().size() * viewport.scale()).toSize();
            auto texture = GLTexture::allocate(GL_RGBA8, size);
            GLFramebuffer framebuffer(texture.get());
            framebuffer.blitFromRenderTarget(target, viewport, all, Rect(QPoint(0, 0), size));
            QImage image(size, QImage::Format_RGBA8888);
            GLFramebuffer::pushFramebuffer(&framebuffer);
            glPixelStorei(GL_PACK_ALIGNMENT, 4);
            glReadPixels(0, 0, size.width(), size.height(), GL_RGBA, GL_UNSIGNED_BYTE, image.bits());
            GLFramebuffer::popFramebuffer();
            image.flipped(Qt::Vertical).convertToFormat(QImage::Format_RGB888).save(m_shot, "PNG", 80);
            m_shot.clear();
        }
        if (!m_on || !ok || m_frames.size() >= 200) {
            return ok;
        }
        const Rect whole = viewport.renderRect().rounded();
        const QSize half(whole.width() / 2, whole.height() / 2);
        if (!m_texture || m_texture->size() != half) {
            m_framebuffer.reset();
            m_texture = GLTexture::allocate(GL_RGBA8, half);
            m_texture->setFilter(GL_LINEAR);
            m_framebuffer = std::make_unique<GLFramebuffer>(m_texture.get());
        }
        m_framebuffer->blitFromRenderTarget(target, viewport, whole, Rect(QPoint(0, 0), half));
        QImage image(half, QImage::Format_RGBA8888);
        GLFramebuffer::pushFramebuffer(m_framebuffer.get());
        glPixelStorei(GL_PACK_ALIGNMENT, 4);
        glReadPixels(0, 0, half.width(), half.height(), GL_RGBA, GL_UNSIGNED_BYTE, image.bits());
        GLFramebuffer::popFramebuffer();
        QString line = QString::number(m_clock.elapsed()) + (effects->activeFullScreenEffect() ? u" slide"_s : u" -"_s);
        for (EffectWindow *w : effects->stackingOrder()) {
            if (w->isNormalWindow() && !w->isSpecialWindow()) {
                const RectF g = w->frameGeometry();
                line += QStringLiteral(" | %1 %2,%3 %4x%5%6%7").arg(w->windowClass().section(u' ', 0, 0)).arg(g.x()).arg(g.y()).arg(g.width()).arg(g.height())
                            .arg(w->isFullScreen() ? u" FULL"_s : QString(), w->isOnAllDesktops() ? u" ALL"_s : QString());
            }
        }
        m_frames.append(image);
        m_log.append(line);
        return ok;
    }

public Q_SLOTS:
    void start() { m_frames.clear(); m_log.clear(); m_clock.restart(); m_on = true; }
    void shot(const QString &file) { m_shot = file; effects->addRepaintFull(); }
    double scale() const { return m_scale; }
    int stop(const QString &folder)
    {
        m_on = false;
        QDir().mkpath(folder);
        for (int i = 0; i < m_frames.size(); ++i) {
            m_frames[i].flipped(Qt::Vertical).convertToFormat(QImage::Format_RGB888).save(folder + QStringLiteral("/%1.png").arg(i, 3, 10, QLatin1Char('0')), "PNG", 80);
        }
        QFile log(folder + QStringLiteral("/log.txt"));
        if (log.open(QIODevice::WriteOnly)) {
            log.write(m_log.join(u'\n').toUtf8());
        }
        const int n = m_frames.size();
        m_frames.clear();
        return n;
    }
    QString windows() const
    {
        QStringList out;
        for (EffectWindow *w : effects->stackingOrder()) {
            const RectF g = w->frameGeometry();
            out << QStringLiteral("%1 [%2] %3,%4 %5x%6%7%8").arg(w->windowClass(), w->caption()).arg(g.x()).arg(g.y()).arg(g.width()).arg(g.height())
                       .arg(w->isDock() ? u" dock"_s : QString(), w->isNormalWindow() ? u" normal"_s : QString());
        }
        return out.join(u'\n');
    }
    void fullScreen(const QString &name, bool on) { if (Window *w = find(name)) { w->setFullScreen(on); } }
    void fill(const QString &name, bool on) { if (Window *w = find(name)) { w->maximize(on ? MaximizeFull : MaximizeRestore); } }
    void minimise(const QString &name, bool on) { if (Window *w = find(name)) { w->setMinimized(on); } }
    void activate(const QString &name) { if (EffectWindow *w = findEffectWindow(name)) { effects->activateWindow(w); } }
    void place(const QString &name, int x, int y, int width, int height) { if (Window *w = find(name)) { w->moveResize(RectF(x, y, width, height)); } }
    void move(double x, double y) { m_at = QPointF(x, y); Q_EMIT m_pointer.pointerMotionAbsolute(m_at, now(), &m_pointer); Q_EMIT m_pointer.pointerFrame(&m_pointer); }
    void press() { Q_EMIT m_pointer.pointerButtonChanged(BTN_LEFT, PointerButtonState::Pressed, now(), &m_pointer); Q_EMIT m_pointer.pointerFrame(&m_pointer); }
    void release() { Q_EMIT m_pointer.pointerButtonChanged(BTN_LEFT, PointerButtonState::Released, now(), &m_pointer); Q_EMIT m_pointer.pointerFrame(&m_pointer); }
    // Holds the button from where the pointer is and goes to and fro by (dx, dy) `times` times.
    void drag(double dx, double dy, int ms, int times)
    {
        const QPointF from = m_at;
        press();
        auto *timer = new QTimer(this);
        auto clock = std::make_shared<QElapsedTimer>();
        clock->start();
        connect(timer, &QTimer::timeout, this, [=, this] {
            const double t = double(clock->elapsed()) / ms;
            const double way = t >= times ? (times % 2) : (int(t) % 2 ? 1 - (t - int(t)) : t - int(t));
            move(from.x() + dx * way, from.y() + dy * way);
            if (t >= times) {
                release();
                timer->deleteLater();
                timer->stop();
            }
        });
        timer->start(8);
    }

private:
    EffectWindow *findEffectWindow(const QString &name) const
    {
        const auto windows = effects->stackingOrder();
        for (auto it = windows.crbegin(); it != windows.crend(); ++it) {
            if ((*it)->isNormalWindow() && (*it)->windowClass().contains(name)) {
                return *it;
            }
        }
        return nullptr;
    }
    Window *find(const QString &name) const { EffectWindow *w = findEffectWindow(name); return w ? w->window() : nullptr; }
    static std::chrono::microseconds now() { return std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now().time_since_epoch()); }

    Pointer m_pointer;
    QPointF m_at;
    QString m_shot;
    double m_scale = 0;
    bool m_on = false;
    QElapsedTimer m_clock;
    QList<QImage> m_frames;
    QStringList m_log;
    std::unique_ptr<GLTexture> m_texture;
    std::unique_ptr<GLFramebuffer> m_framebuffer;
};

namespace KWin
{
KWIN_EFFECT_FACTORY(Recorder, "metadata.json")
}
#include "rec.moc"
