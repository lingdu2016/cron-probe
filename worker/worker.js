// 浏览器 → 本 Worker(项目域名)→ 平台唯一链接 → Go 启动器
export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const origin = new URL(env.ORIGIN);

    const target = new URL(origin);
    target.pathname = url.pathname;
    target.search = url.search;

    const upstream = new Request(target, request);
    // 用 set 覆盖访问者自带的同名请求头,防止伪造
    upstream.headers.set('X-Public-Host', url.host);
    upstream.headers.set('X-Proxy-Key', env.PROXY_KEY);
    upstream.headers.set('X-Client-IP', request.headers.get('CF-Connecting-IP') || '');

    // no-store 很重要:各项目的上游地址相同,缓存会串项目
    let response;
    try {
      response = await fetch(upstream, { redirect: 'manual', cache: 'no-store' });
    } catch (e) {
      // 平台重启等原因导致连不上时,给出明确提示;详细原因看 Worker 日志
      console.error('上游请求失败:', e.message);
      return new Response('上游暂时无法访问,请稍后再试', {
        status: 502,
        headers: { 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': 'no-store' },
      });
    }

    const location = response.headers.get('Location');
    if (location && response.status >= 300 && response.status < 400) {
      let to = null;
      try {
        to = new URL(location, target);
      } catch {
        // 地址格式异常,原样返回
      }
      // 只改写指向平台地址的跳转,跳到外站的保持不变
      if (to && to.host === origin.host) {
        to.protocol = url.protocol;
        to.host = url.host;
        const headers = new Headers(response.headers);
        headers.set('Location', to.href);
        return new Response(null, { status: response.status, headers });
      }
    }
    return response; // 原样返回,WebSocket 和 SSE 也适用
  },
};
