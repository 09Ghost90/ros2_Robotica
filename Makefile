IMAGEM ?= plotter_ponte
IP_ESP ?= 192.168.0.6
PORTA_ESP ?= 13415
PC ?= 127.0.0.1
CSV ?= desenho.csv
VEL ?= 1.0

DOCKER = docker run --rim -it --net=host --ipc=host

.PHONY: help build ponte replay esp_falso teste bash enviar enviar_forcar limpar

help:
	@echo "make build	- Gera a imagem docker (Executar apenas uma única vez)"
	@echo "make ponte IP_ESP=x.x.x.x	- Executa a ponte ligada ao ESP32"
	@echo "make replay [VEL=2.0]	- Replay dos logs no RViz"
	@echo "make enviar CSV=caminho/Arquivo.csv [PC=ip]	- Manda o desenho e salva os logs"
		@echo "make esp_falso / make teste - teste sem o robo, em 2 terminais (1: ESP falso na porta 13416, 2: ponte apontando para o falso)"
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

esp_falso:
	$(DOCKER) $(IMAGEM) esp_falso

teste:
	$(DOCKER) $(IMAGEM) teste

bash:
	$(DOCKER) $(IMAGEM) bash

enviar:
	python3 cliente/enviar_csv.py $(PC) $(CSV)

enviar_forcar:
	python3 cliente/enviar_csv.py $(PC) $(CSV) --forcar

limpar:
	docker rmi $(IMAGEM)
