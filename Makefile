IMAGEM ?= plotter_ponte
IP_ESP ?= 192.168.0.6
PORTA_ESP ?= 13415
PC ?= 127.0.0.1
CSV ?= desenho.csv
VEL ?= 1.0

DOCKER = docker run --rm -it --net=host --ipc=host

.PHONY: help build ponte replay ao_vivo bash enviar enviar_forcar limpar ip

help:
	@echo "make build	- Gera a imagem docker (Executar apenas uma única vez)"
	@echo "make ponte IP_ESP=x.x.x.x	- Executa a ponte ligada ao ESP32"
	@echo "make replay [VEL=2.0]	- Replay dos logs no RViz"
	@echo "make ao_vivo	- Robô ao vivo no RViz (estado UDP do ESP32)"
	@echo "make enviar CSV=desenhos/Arquivo.csv [PC=ip]	- Manda o desenho e salva os logs"
	@echo "make enviar_forcar CSV=...     - envia mesmo com mais de 113 pontos"
	@echo "make bash                      - terminal com ROS (ros2 topic list...)"
	@echo "make limpar                    - apaga a imagem"

build:
	docker build -t $(IMAGEM) .

ponte:
	$(DOCKER) -e IP_ESP=$(IP_ESP) -e PORTA_ESP=$(PORTA_ESP) $(IMAGEM) ponte

replay:
	xhost +local: >/dev/null
	$(DOCKER) -e DISPLAY=$(DISPLAY) -v /tmp/.X11-unix:/tmp/.X11-unix $(IMAGEM) replay velocidade:=$(VEL)

ao_vivo:
	xhost +local: >/dev/null
	$(DOCKER) -e DISPLAY=$(DISPLAY) -v /tmp/.X11-unix:/tmp/.X11-unix $(IMAGEM) ao_vivo

bash:
	$(DOCKER) $(IMAGEM) bash

enviar:
	python3 cliente/enviar_csv.py $(PC) "$(CSV)"

enviar_forcar:
	python3 cliente/enviar_csv.py $(PC) "$(CSV)" --forcar

limpar:
	docker rmi $(IMAGEM)

ip:
	@echo "IPs deste PC (passe para quem envia o desenho):"
	@ip -4 -o addr show scope global | awk '{print "  " $$2 ": " $$4}' | sed 's#/.*##'