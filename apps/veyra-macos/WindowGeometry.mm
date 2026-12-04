#include "FileJobs.h"
#include <QPointer>
#include <QWindow>
#import <AppKit/AppKit.h>

void FileJobs::setWindowGeometry(QObject* window, QRect rect) {
    if (auto* w=qobject_cast<QWindow*>(window)) w->setGeometry(rect);
}

void FileJobs::restoreZoomAfterFullscreen(QObject* window, QRect rect) {
    auto* w=qobject_cast<QWindow*>(window);
    if (!w) return;
    NSView* view=(__bridge NSView*)reinterpret_cast<void*>(w->winId());
    NSWindow* native=view.window;
    if (!native) return;

    auto* center=NSNotificationCenter.defaultCenter;
    QPointer<QWindow> target=w;
    __block __weak id observer;
    __block QMetaObject::Connection destroyed;
    id observerToken=[center addObserverForName:NSWindowDidExitFullScreenNotification object:native queue:nil
        usingBlock:^(NSNotification*) {
            [NSNotificationCenter.defaultCenter removeObserver:observer];
            observer=nil;
            QObject::disconnect(destroyed);
            if (!target) return;
            // Let Qt finish applying Cocoa's restored window state first.
            QMetaObject::invokeMethod(target.data(), [target,rect] {
                if (target && target->property("macZoomRestore").toRect().isValid()
                    && target->visibility()!=QWindow::FullScreen)
                    target->setGeometry(rect);
            }, Qt::QueuedConnection);
        }];
    observer=observerToken;
    destroyed=QObject::connect(w,&QObject::destroyed,[observerToken] {
        [NSNotificationCenter.defaultCenter removeObserver:observerToken];
    });
}
