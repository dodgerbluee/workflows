# The smallest app the pipeline can build, start, release and roll back.
FROM busybox:1.37
ARG VERSION=dev
RUN mkdir /www && echo "$VERSION" > /www/healthz
EXPOSE 8080
CMD ["httpd", "-f", "-p", "8080", "-h", "/www"]
