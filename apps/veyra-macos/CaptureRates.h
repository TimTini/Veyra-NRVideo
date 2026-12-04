#pragma once
#include <QCameraFormat>
#include <QVariantList>

QVariantList nativeCaptureRates(const QByteArray& uid, const QCameraFormat& format);
bool applyCaptureRate(const QByteArray& uid, const QCameraFormat& format, double fps);
bool supportsCaptureRate(const QByteArray& uid, const QCameraFormat& format, double fps);
