# FRR router + nftables

FROM quay.io/frrouting/frr:10.4.5

RUN apk add --no-cache nftables

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

CMD ["/usr/local/bin/entrypoint.sh"]
