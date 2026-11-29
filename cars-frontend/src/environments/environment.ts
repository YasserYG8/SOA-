// Production build (ng build): the app is served by the nginx gateway, which also forwards
// /api and /brand to cars_proj and /auth/... to users_proj. Relative URLs keep every call on the
// address the visitor opened, so the same build works on localhost, in CI and on a server.
export const environment = {
  production: true,
  apiURL: '/api',
  apiURLBrand: '/brand',
  authURL: '/auth',
};
