// Copyright 2026 Rubén Domínguez. SPDX-License-Identifier: GPL-3.0-or-later
'use strict';

const { setTimeout: delay } = require('node:timers/promises');

async function readEnrollmentSeed(security, decodeQr) {
    const qr = security.getByRole('img', { name: 'Authenticator setup QR code' });
    await qr.waitFor();
    const { pixels, width, height } = await qr.evaluate(async image => {
        await image.decode();
        const canvas = document.createElement('canvas');
        canvas.width = image.naturalWidth;
        canvas.height = image.naturalHeight;
        const context = canvas.getContext('2d');
        context.drawImage(image, 0, 0);
        const bitmap = context.getImageData(0, 0, canvas.width, canvas.height);
        return { pixels: Array.from(bitmap.data), width: bitmap.width, height: bitmap.height };
    });
    const decoded = decodeQr(Uint8ClampedArray.from(pixels), width, height);
    if (!decoded?.data.startsWith('otpauth://totp/')) {
        throw new Error('Enrollment QR is not a TOTP URI');
    }
    const encoded = new URL(decoded.data).searchParams.get('secret');
    if (!encoded || !/^[A-Z2-7]{32}$/.test(encoded)) {
        throw new Error('Invalid enrollment seed format');
    }
    const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
    const bits = [...encoded].map(letter => alphabet.indexOf(letter).toString(2).padStart(5, '0')).join('');
    return Buffer.from(bits.match(/.{8}/g).map(byte => parseInt(byte, 2)));
}

async function verifyFactors({ page, newContext, signIn, isAuthenticated, credential, decodeQr, authenticatorCode, setStage }) {
    setStage('TOTP enrollment');
    await page.goto('/index.php?r=userSettingsManager/index&tab=security');
    const security = page.getByRole('tabpanel', { name: 'Security' });
    await security.getByLabel('Current password').fill(credential.password);
    await security.getByRole('button', { name: 'Enable authenticator', exact: true }).click();
    const seed = await readEnrollmentSeed(security, decodeQr);
    const enrollmentCode = authenticatorCode(seed);
    await security.getByRole('textbox', { name: 'Authenticator code' }).fill(enrollmentCode);
    await security.getByRole('button', { name: 'Confirm authenticator', exact: true }).click();
    await security.getByRole('heading', { name: 'New recovery codes', exact: true }).waitFor();
    const issuedCodes = await security.locator('li code').allTextContents();
    if (issuedCodes.length !== 10 || new Set(issuedCodes).size !== 10 || issuedCodes.some(code => !code.trim())) {
        throw new Error('Expected ten unique recovery codes');
    }
    const recoveryCode = issuedCodes[0].trim();
    await security.getByRole('button', { name: 'Done', exact: true }).click();
    await security.locator('li code').first().waitFor({ state: 'hidden' });
    console.log('TOTP enrollment issued ten unique recovery codes and dismissed them.');

    async function checkChallenge(method, code, replay, setPhase) {
        const context = await newContext();
        try {
            const challenge = await context.newPage();
            await signIn(challenge, credential, 'login/challenge', setPhase);
            setPhase('pending session');
            const pendingStatus = await challenge.evaluate(async () =>
                (await fetch('/index.php?r=bootstrap/getEnvironment')).status
            );
            if (pendingStatus !== 403) {
                throw new Error('Primary credentials bypassed the factor challenge');
            }
            setPhase('challenge form');
            const form = challenge.locator('form').filter({ has: challenge.locator('input[name="verificationCode"]') });
            await form.locator('select[name="action"]').selectOption(method);
            // The production local-login challenge can require the primary credentials again.
            if (await form.locator('input[name="pass"]').count()) {
                await form.locator('input[name="user"]').fill(credential.login);
                await form.locator('input[name="pass"]').fill(credential.password);
            }
            setPhase('challenge code');
            const value = await code();
            await form.locator('input[name="verificationCode"]').fill(value);
            setPhase('challenge submission');
            await form.getByRole('button', { name: 'Sign in', exact: true }).click();
            if (replay) {
                setPhase('rejection');
                await challenge.getByRole('alert').waitFor();
                if (await isAuthenticated(challenge)) {
                    throw new Error('A consumed recovery code authenticated');
                }
            } else {
                setPhase('authenticated navigation');
                await challenge.waitForURL(url => url.searchParams.get('r') === 'index', { timeout: 15000 });
                setPhase('authenticated session');
                if (!await isAuthenticated(challenge)) {
                    throw new Error('Factor did not authenticate the session');
                }
                if (method === 'recover') {
                    await challenge.locator('main > [data-totp-recovery-notice]').waitFor();
                }
            }
        } finally {
            await context.close();
        }
    }

    let failedStage;
    let recoverySucceeded = false;
    const pending = [
        ['TOTP sign-in', 'authenticator', async () => {
            // The confirmation code was already consumed during enrollment.
            const deadline = Date.now() + 35000;
            while (authenticatorCode(seed) === enrollmentCode && Date.now() < deadline) {
                await delay(250);
            }
            const code = authenticatorCode(seed);
            if (code === enrollmentCode) throw new Error('No fresh time window');
            return code;
        }],
        ['Recovery-code sign-in', 'recover', () => recoveryCode],
        ['Recovery-code replay rejection', 'recover', () => recoveryCode, true],
    ];
    for (const [label, method, code, replay] of pending) {
        if (replay && !recoverySucceeded) continue;
        let stage = label;
        try {
            await checkChallenge(method, code, replay, phase => { stage = `${label}: ${phase}`; });
            if (method === 'recover' && !replay) recoverySucceeded = true;
            console.log(`${label} passed in a new browser session.`);
        } catch {
            failedStage ??= stage;
            console.error(`${stage} failed.`);
        }
    }
    if (failedStage) {
        setStage(failedStage);
        throw new Error('One or more factor checks failed');
    }
}

module.exports = { verifyFactors };
