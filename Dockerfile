FROM python:3.12-slim
ARG SEED=19
LABEL org.bytown.seed=$SEED
LABEL org.bytown.course=NET2008
WORKDIR /app
COPY linkwatch.py server.py ./
EXPOSE 8819
CMD ["python", "server.py"]
