# Dockerfile do microsserviço front-end do Sock Shop (Node.js)
# Baseado no Dockerfile oficial do projeto, com ajustes para CI/CD e healthcheck.
FROM node:10-alpine

ENV NODE_ENV=production
ENV PORT=8079
EXPOSE 8079

# Usuário não-root (boa prática de segurança)
RUN addgroup mygroup && adduser -D -G mygroup myuser \
    && mkdir -p /usr/src/app && chown -R myuser /usr/src/app

WORKDIR /usr/src/app

# Instala dependências primeiro (melhor cache de build)
COPY package.json yarn.lock ./
RUN chown myuser /usr/src/app/yarn.lock || true
USER myuser
RUN yarn install

# Copia o restante do código
COPY . /usr/src/app

# Verificação de saúde do container (evidência de container saudável)
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
    CMD wget -qO- http://localhost:8079/ >/dev/null 2>&1 || exit 1

# Inicia a aplicação (npm start -> node server.js)
CMD ["npm", "start"]
