FROM public.ecr.aws/lambda/nodejs:18

WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci --only=production

COPY index.js .

USER nobody

CMD ["node", "index.js"]