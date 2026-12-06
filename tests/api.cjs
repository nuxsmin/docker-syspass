// Copyright 2026 Rubén Domínguez. SPDX-License-Identifier: GPL-3.0-or-later
'use strict';

async function verifyAuthorizedApi(page, fixture, setStage = () => {}) {
    setStage('authorized JSON-RPC');
    const url = new URL(page.url());
    if (!['localhost', '127.0.0.1'].includes(url.hostname) || !url.port) {
        throw new Error('API verification requires an isolated loopback deployment');
    }

    // Keep the API token and response contents in the browser. Return only check status.
    const failed = await page.evaluate(async ({ userId, accounts }) => {
        let stage = 'API token provisioning';
        try {
            const environment = await fetch('/index.php?r=bootstrap/getEnvironment', { redirect: 'error' });
            const session = (await environment.json()).data;
            if (!environment.ok || session?.loggedin !== true || !session.csrf) return stage;

            const creation = await fetch('/index.php?r=authToken/saveCreate', {
                method: 'POST',
                redirect: 'error',
                headers: { 'X-CSRF': session.csrf, 'X-Requested-With': 'XMLHttpRequest' },
                body: new URLSearchParams({
                    users: String(userId),
                    actions: '2', // AclActionsInterface::ACCOUNT_SEARCH in the pinned app.
                    expire_date_unix: String(Math.floor(Date.now() / 1000) + 300),
                }),
            });
            const authorization = await creation.json();
            const authToken = authorization.data?.token;
            if (!creation.ok || authorization.status !== 'OK' || !/^[0-9a-f]{64}$/.test(authToken)) return stage;

            async function rpc(method, id, params) {
                const response = await fetch('/api.php', {
                    method: 'POST',
                    credentials: 'omit',
                    redirect: 'error',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({ jsonrpc: '2.0', method, id, params: { authToken, ...params } }),
                });
                return response.json();
            }

            for (const [index, account] of accounts.entries()) {
                stage = `authorized account search ${index + 1}`;
                const requestId = index + 1;
                const reply = await rpc('account/search', requestId, { text: account.name });
                if (reply.jsonrpc !== '2.0' || reply.id !== requestId || reply.result?.resultCode !== 0) return stage;
                const results = reply.result.result;
                if (!Array.isArray(results) || results.length !== 1 ||
                    results[0].id !== account.id || results[0].name !== account.name) {
                    return stage;
                }
            }

            stage = 'out-of-scope account view';
            const denied = await rpc('account/view', 3, { id: accounts[0].id });
            if (denied.jsonrpc !== '2.0' || denied.id !== 3 || denied.error?.code !== -32603 ||
                Object.hasOwn(denied, 'result')) {
                return stage;
            }
            return null;
        } catch {
            return stage;
        }
    }, {
        userId: fixture.ids.users.admin,
        accounts: [
            { id: fixture.ids.accounts.parent, name: fixture.names.parentAccount },
            { id: fixture.ids.accounts.child, name: fixture.names.childAccount },
        ],
    });

    if (failed !== null) {
        setStage(failed);
        throw new Error('Scoped API token verification failed');
    }

    console.log('Two authorized JSON-RPC searches and out-of-scope view rejection passed.');
}

module.exports = { verifyAuthorizedApi };
