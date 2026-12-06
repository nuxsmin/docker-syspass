// Copyright 2026 Rubén Domínguez. SPDX-License-Identifier: GPL-3.0-or-later
'use strict';

const { readFileSync } = require('node:fs');
const { createRequire } = require('node:module');
const playwrightPath = require.resolve(process.env.PACKAGING_PLAYWRIGHT_MODULE);
const { chromium } = require(playwrightPath);
const { verifyFactors } = require('./totp.cjs');

async function signIn(page, credential, destination = 'index', setStage = () => {}) {
    await page.goto('/index.php?r=login/index');
    setStage('login page initialization');
    await page.waitForFunction(
        "typeof sysPassApp !== 'undefined' && sysPassApp.config?.PKI?.AVAILABLE === true"
    );
    setStage('administrator sign-in');
    await page.locator('#user').fill(credential.login);
    await page.locator('#pass').fill(credential.password);
    await page.locator('#pass').press('Tab');
    await page.locator('#btnLogin').click();
    await page.waitForURL(url => url.searchParams.get('r') === destination, { timeout: 15000 });
}

async function isAuthenticated(page) {
    const response = await page.request.get('/index.php', { params: { r: 'bootstrap/getEnvironment' } });
    return response.ok() && (await response.json()).data?.loggedin === true;
}

async function verifyRestoredSignIn() {
    const [baseURL, fixturePath, authenticatorHelper] = process.argv.slice(2);
    if (!/^http:\/\/127\.0\.0\.1:\d+$|^https:\/\/localhost:\d+$/.test(baseURL)) {
        throw new Error('Invalid loopback origin');
    }

    const fixture = JSON.parse(readFileSync(fixturePath, 'utf8'));
    const throughCaddy = baseURL.startsWith('https:');
    const browser = await chromium.launch({ executablePath: process.env.PACKAGING_CHROMIUM });
    let stage = 'login page';
    try {
        const newContext = async () => {
            // The integration test separately verifies Caddy's certificate with its test CA.
            const context = await browser.newContext({ baseURL, ignoreHTTPSErrors: throughCaddy });
            await context.route('**/*', route =>
                new URL(route.request().url()).origin === baseURL ? route.continue() : route.abort()
            );
            return context;
        };
        const context = await newContext();
        const page = await context.newPage();
        const credential = fixture.credentials.admin;
        const setStage = value => { stage = value; };
        await signIn(page, credential, 'index', setStage);

        stage = 'authenticated environment';
        if (!await isAuthenticated(page)) {
            throw new Error('Authenticated environment not available');
        }
        stage = 'authenticated session cookie';
        if (throughCaddy && !(await context.cookies()).some(cookie =>
            cookie.name === 'PHPSESSID' && cookie.secure && cookie.httpOnly
        )) {
            throw new Error('Secure session cookie not available');
        }
        console.log('Restored browser sign-in passed.');
        if (authenticatorHelper) {
            let apiFailureStage;
            try {
                stage = 'API test setup';
                const { verifyAuthorizedApi } = require('./api.cjs');
                await verifyAuthorizedApi(page, fixture, setStage);
            } catch {
                apiFailureStage = stage;
                console.error(`Authorized API verification failed at ${stage}.`);
            }
            stage = 'TOTP test dependencies';
            const decodeQr = createRequire(playwrightPath)('jsqr');
            const { authenticatorCode } = require(authenticatorHelper);
            await verifyFactors({ page, newContext, signIn, isAuthenticated, credential, decodeQr, authenticatorCode, setStage });
            if (apiFailureStage) {
                stage = apiFailureStage;
                throw new Error('Authorized API check failed');
            }
        }
    } catch {
        throw new Error(`Browser verification failed at ${stage}.`);
    } finally {
        await browser.close();
    }
}

verifyRestoredSignIn().catch(error => {
        console.error(error.message.startsWith('Browser verification failed')
            ? error.message
            : 'Could not start browser verification.');
        process.exitCode = 1;
});
